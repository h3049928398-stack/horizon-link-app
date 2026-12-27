import 'dart:math' as math;

import '../horizon_game.dart';
import '../workshop.dart';

const sections = [
  '轮胎',
  '齿比',
  '车轮定位',
  '防倾杆',
  '弹簧与车高',
  '阻尼',
  '空气动力',
  '刹车',
  '差速器',
];
const drives = ['前驱', '后驱', '四驱'];
const targets = [
  '持续侧滑与回正',
  '湿地抓地与制动',
  '兼顾加速与操控',
  '混合路面稳定性',
  '高速与变道稳定性',
  '起步与冲线加速',
  '通过性与落地稳定',
  '弯道与圈速',
];

class Item {
  const Item(this.id, this.title, this.group, [this.unit = '']);
  final String id, title, unit;
  final int group;
  bool get rear => id.endsWith('R');
}

final items = <Item>[
  const Item('psiF', '前胎压', 0, 'bar'),
  const Item('psiR', '后胎压', 0, 'bar'),
  const Item('final', '最终传动比', 1),
  for (int i = 1; i <= 10; i++) Item('gear$i', '第 $i 挡', 1),
  for (final axle in ['F', 'R']) ...[
    Item('camber$axle', axle == 'F' ? '前外倾角' : '后外倾角', 2, '°'),
    Item('toe$axle', axle == 'F' ? '前束（前轮）' : '前束（后轮）', 2, '°'),
  ],
  const Item('caster', '主销后倾角', 2, '°'),
  for (final (key, title, g, unit) in [
    ('bar', '防倾杆', 3, ''),
    ('spring', '弹簧', 4, 'kgf/mm'),
    ('height', '车高', 4, 'cm'),
    ('rebound', '回弹', 5, ''),
    ('bump', '压缩', 5, ''),
    ('aero', '下压力', 6, 'kgf'),
  ])
    for (final rear in [false, true])
      Item(key + (rear ? 'R' : 'F'), (rear ? '后' : '前') + title, g, unit),
  const Item('balance', '制动平衡', 7, '%'),
  const Item('pressure', '制动压力', 7, '%'),
  for (final rear in [false, true])
    for (final accel in [true, false])
      Item(
        (accel ? 'acc' : 'dec') + (rear ? 'R' : 'F'),
        (rear ? '后轴' : '前轴') + (accel ? '加速锁止' : '减速锁止'),
        8,
        '%',
      ),
  const Item('center', '中央分配至后轴', 8, '%'),
];
final byId = {for (final i in items) i.id: i};

// Fold full-width numeric input before parsing or displaying it. The
// one-to-one conversion preserves the IME selection and composing offsets.
String normalizeDecimal(String s) => String.fromCharCodes(
  s.codeUnits.map((c) {
    const widthOffset = 0xfee0;
    final ascii = c - widthOffset;
    if (ascii >= 0x30 && ascii <= 0x39 || ascii == 0x2d || ascii == 0x2e) {
      return ascii;
    }
    return c == 0x3002 || c == 0x2c || ascii == 0x2c ? 0x2e : c;
  }),
);

double? number(String? s) {
  final n = double.tryParse(normalizeDecimal(s?.trim() ?? ''));
  return n != null && n.isFinite && n.abs() <= 1000000 ? n : null;
}

String display(num n) =>
    n.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');

class Scale {
  const Scale(this.lo, this.hi, this.step);
  final double lo, hi, step;
  double get span => hi - lo;
  static const factor = 1000000;
  double snap(double x) {
    final a = (lo * factor).round(),
        s = (step * factor).round(),
        count = ((hi * factor).round() - a) ~/ s;
    return (a + (((x * factor - a) / s).clamp(0, count).round()) * s) / factor;
  }

  bool accepts(double n) => snap(n) == n;
}

const compounds = {
  'Street': '街道胎',
  'Sport': '运动胎',
  'Race Semi-Slick': '竞赛半热熔胎',
  'Race Slick': '竞赛光头胎',
  'Rally': '拉力胎',
  'Drift': '漂移胎',
  'Snow': '雪地胎',
  'Drag': '直线加速胎',
};

final _size = RegExp(
  r'^([1-9]\d{2})/([1-9]\d)R([1-9]\d)$',
  caseSensitive: false,
);
bool validTyre(String value) => _size.hasMatch(value);
double? circumference(String? size) {
  final m = _size.firstMatch(size ?? '');
  if (m == null) return null;
  return math.pi *
      (25.4 * int.parse(m[3]!) + .02 * int.parse(m[1]!) * int.parse(m[2]!)) /
      1000;
}

// Experimental cold-pressure offsets in bar, not game constants.
const _pressure = <String, (double, double)>{
  'Street': (0, 0),
  'Sport': (-.05, -.05),
  'Race Semi-Slick': (-.10, -.10),
  'Race Slick': (-.15, -.15),
  'Rally': (-.15, -.15),
  'Drift': (-.05, .15),
  'Snow': (-.10, -.10),
  'Drag': (-.20, -.20),
};

class TuneInput {
  TuneInput(
    this.game,
    this.car,
    this.drive,
    this.type,
    this.fields,
    this.active,
  );
  HorizonGame game;
  int car, drive;
  TuneType type;
  final Map<String, String> fields;
  final Set<String> active;
  double? n(String key) => number(fields[key]);
  int? get pi => int.tryParse(fields['pi'] ?? '');
  double? get frontWheel => circumference(fields['frontTyre']);
  double? get rearWheel => circumference(fields['rearTyre']);
  double? get driveWheel {
    final f = frontWheel, r = rearWheel;
    if (drive == 0) return f;
    if (drive == 1) return r;
    return f == null || r == null ? null : (f + r) / 2;
  }

  int get gears => int.tryParse(fields['gears'] ?? '') ?? 0;
  bool available(Item i) {
    if (i.id.startsWith('gear')) {
      return gears >= 2 && gears <= 10 && int.parse(i.id.substring(4)) <= gears;
    }
    if (i.group != 8) return true;
    if (i.id == 'center') return drive == 2;
    return drive == 2 || (i.rear ? drive == 1 : drive == 0);
  }

  String unit(Item i) =>
      (fields['${i.id}.unit'] ?? '').isEmpty ? i.unit : fields['${i.id}.unit']!;
  Scale? scale(String k) {
    final l = n('$k.lo'), u = n('$k.hi'), s = n('$k.step');
    if (l == null ||
        u == null ||
        s == null ||
        l >= u ||
        s < 0.000001 ||
        s > u - l + 1e-9) {
      return null;
    }
    if ([l, u, s].any((v) => (v * Scale.factor).round() / Scale.factor != v)) {
      return null;
    }
    if (byId[k]!.group != 2 && l < 0) return null;
    if (byId[k]!.group == 1 && l <= 0) return null;
    if ((byId[k]!.group == 8 || k == 'balance') && u > 100) return null;
    return Scale(l, u, s);
  }

  TuneInput copy() =>
      TuneInput(game, car, drive, type, {...fields}, {...active});
  Map<String, dynamic> json() => {
    'game': game.name,
    'car': car,
    'drive': drive,
    'type': type.name,
    'fields': fields,
    'active': active.toList(),
  };
}

class Calculation {
  final values = <String, double>{};
  final reasons = <String, String>{};
}

// Trial offsets in fractions of slider travel; these are not measured vehicle constants.
double _offset(TuneType t, Item i) {
  final k = i.id;
  return switch (t) {
    TuneType.drift => k == 'barR' ? 0.02 : 0,
    TuneType.rain => i.group == 3 ? -.02 : 0,
    TuneType.rally =>
      k.startsWith('height')
          ? 0.05
          : i.group == 3 || k.startsWith('spring')
          ? -.02
          : 0,
    TuneType.wangan => i.group == 6 ? -.02 : 0,
    TuneType.offroad =>
      k.startsWith('height')
          ? 0.05
          : i.group == 3
          ? -.05
          : k.startsWith('bump')
          ? -.02
          : 0,
    TuneType.circuit =>
      k.startsWith('height')
          ? -.02
          : i.group == 6 || i.group == 3
          ? 0.02
          : 0,
    _ => 0,
  };
}

Calculation calculate(TuneInput input) {
  final result = Calculation(), n = input.n, t = input.type;
  final out = result.values, notes = result.reasons;
  for (final i in items) {
    final k = i.id;
    if (!input.active.contains(k) || !input.available(i)) continue;
    final r = input.scale(k), b = n(k);
    notes[k] = '补充有效上下限和步长';
    if (r == null) continue;
    if ((input.fields[k] ?? '').isNotEmpty && (b == null || !r.accepts(b))) {
      notes[k] = '原值超出范围或不符合步长';
      continue;
    }
    double? x = b;
    var why = '保留改装基准';
    final d = _offset(t, i);
    if (i.group == 0 && b != null) {
      final size = _size.firstMatch(
        input.fields[i.rear ? 'rearTyre' : 'frontTyre'] ?? '',
      );
      final width = size == null ? 0 : (int.parse(size[1]!) - 245);
      final label = input.fields['tyre']?.trim().toLowerCase();
      final compound = compounds.entries
          .where((e) => e.key.toLowerCase() == label || e.value == label)
          .firstOrNull
          ?.key;
      final offsets = _pressure[compound];
      final unit = input.unit(i).trim().toLowerCase();
      final factor = const {
        'bar': 1.0,
        'atm': 1 / 1.01325,
        '大气压': 1 / 1.01325,
        'psi': 14.5037738,
        'kpa': 100.0,
      }[unit];
      if (factor != null && (size != null || offsets != null)) {
        final driven = input.drive == 2 || input.drive == (i.rear ? 1 : 0);
        final mix = compound == 'Drag' && !driven
            ? 0.0
            : (i.rear ? offsets?.$2 : offsets?.$1) ?? 0.0;
        final delta = (mix - (width * .001).clamp(-.10, .10)).clamp(-.30, .30);
        x = b + delta * factor;
        why = '胎宽与配方试算 ${delta >= 0 ? "+" : ""}${delta.toStringAsFixed(2)} bar';
      } else if (factor == null) {
        why = '单位未识别，保留原值';
      }
    } else if (k == 'final') {
      final speed = n('target'),
          rpm = n('rpm'),
          wheel = input.driveWheel,
          top = n('last'),
          ref = n('ref');
      if (speed != null && speed > 0) {
        if (rpm != null &&
            wheel != null &&
            top != null &&
            rpm > 0 &&
            wheel > 0 &&
            top > 0) {
          x = .06 * rpm * wheel / (speed * top);
          why = '按目标速度反推（不含打滑与风阻）';
        } else if (ref != null && ref > 0 && b != null) {
          x = b * ref / speed;
          why = '按同挡同转速参考车速估算';
        } else {
          notes[k] = '补充原终传和参考车速，或转速、驱动轮规格及最高挡比';
          continue;
        }
      } else {
        notes[k] = '请补充目标车速';
        continue;
      }
    } else if (k.startsWith('gear')) {
      final a = n('first'), z = n('last');
      if (a == null || z == null || a <= z || z <= 0) {
        notes[k] = '首挡比需大于最高挡比且均为正';
        continue;
      }
      final index = int.parse(k.substring(4));
      x = a * math.pow(z / a, (index - 1) / (input.gears - 1)).toDouble();
      why = '首末挡之间等比排列';
    } else if ((k.startsWith('spring') || i.group == 3) && b == null) {
      final w = n('front');
      if (w == null || w <= 0 || w >= 100) {
        notes[k] = '补充前轴配重或原值';
        continue;
      }
      x = r.lo + r.span * (i.rear ? 1 - w / 100 : w / 100);
      why = '按该轴静态配重插值';
    } else if (k.startsWith('spring') &&
        b != null &&
        (n('referenceWeight') ?? 0) > 0 &&
        (n('weight') ?? 0) > 0) {
      x = b * n('weight')! / n('referenceWeight')!;
      why = '同套悬挂按车重比例估算';
    } else if (k.startsWith('bump') && b != null) {
      final other = i.rear ? 'reboundR' : 'reboundF';
      final ref = n(other), adjusted = out[other];
      if (ref != null && ref > 0 && adjusted != null) {
        x = b * adjusted / ref;
        why = '保持原压缩与回弹比例';
      }
    } else if (k.startsWith('acc') && b != null) {
      final steps = t == TuneType.rain
          ? -1
          : t == TuneType.drag || (t == TuneType.drift && i.rear)
          ? 1
          : 0;
      x = b + steps * r.step;
      if (steps != 0) why = '加速锁止 ${steps > 0 ? "+1" : "−1"} 格';
    }
    if (x == null) {
      notes[k] = '请补充当前改装原值';
      continue;
    }
    if (d != 0) {
      x += r.span * d;
      why =
          '${why.startsWith("保留") ? "改装基准" : why} ${d > 0 ? "+" : "−"} ${(d.abs() * 100).round()}% 行程';
    }
    final v = r.snap(x);
    out[k] = v;
    notes[k] =
        why +
        (x < r.lo || x > r.hi
            ? ' · 已限幅'
            : (v - x).abs() > 1e-8
            ? ' · 已对齐刻度'
            : '');
  }
  double? previous;
  final ratios = out.keys.where((k) => k.startsWith('gear')).toList();
  for (final k in ratios) {
    if (previous != null && out[k]! >= previous) {
      for (final key in ratios) {
        out.remove(key);
        notes[key] = '取整后挡比未递减，请调整首末挡或范围';
      }
      break;
    }
    final rpm = n('rpm');
    if (previous != null &&
        rpm != null &&
        rpm > 0 &&
        int.parse(k.substring(4)) == ratios.indexOf(k) + 1 &&
        ratios.first == 'gear1') {
      notes[k] = '${notes[k]} · 升挡后约 ${(rpm * out[k]! / previous).round()} rpm';
    }
    previous = out[k];
  }
  final finalDrive = out['final'],
      last = out['gear${input.gears}'] ?? n('last'),
      rpm = n('rpm'),
      wheel = input.driveWheel;
  if (finalDrive != null &&
      last != null &&
      last > 0 &&
      rpm != null &&
      rpm > 0 &&
      wheel != null &&
      wheel > 0) {
    notes['final'] =
        '${notes['final']} · 理论 ${(.06 * rpm * wheel / (last * finalDrive)).toStringAsFixed(1)} km/h';
  }
  return result;
}

class TunePlan {
  TunePlan._(
    this.id,
    this.name,
    this.created,
    this.updated,
    this.version,
    this.input,
    this.recommended,
    this.notes,
    this.edits,
    this.done,
  );
  final String id;
  String name;
  final int created, version;
  int updated;
  final TuneInput input;
  final Map<String, double> recommended, edits;
  final Map<String, String> notes;
  final Set<String> done;
  factory TunePlan.create(TuneInput input, String name, Calculation c) {
    final now = DateTime.now().microsecondsSinceEpoch;
    return TunePlan._(
      '$now',
      name,
      now,
      now,
      2,
      input.copy()..fields.remove('wheel'),
      {...c.values},
      {...c.reasons},
      {},
      {},
    );
  }
  double value(String k) => edits[k] ?? recommended[k]!;
  void change(String k, double v) {
    if (!recommended.containsKey(k) || !input.scale(k)!.accepts(v)) {
      throw ArgumentError.value(v);
    }
    if (value(k) != v) done.remove(k);
    if (v == recommended[k]) {
      edits.remove(k);
    } else {
      edits[k] = v;
    }
  }

  void reset() {
    for (final k in edits.keys.toList()) {
      change(k, recommended[k]!);
    }
  }

  TunePlan copy({bool fork = false}) {
    final now = DateTime.now().microsecondsSinceEpoch;
    return TunePlan._(
      fork ? '$now' : id,
      name,
      fork ? now : created,
      fork ? now : updated,
      version,
      input.copy(),
      {...recommended},
      {...notes},
      {...edits},
      {...done},
    );
  }

  Map<String, dynamic> json() => {
    'schema': 1,
    'id': id,
    'name': name,
    'created': created,
    'updated': updated,
    'formula': version,
    ...input.json(),
    'recommended': recommended,
    'notes': notes,
    'edits': edits,
    'done': done.toList(),
  };
}

List<TunePlan>? readTunes(Map<String, dynamic> data) {
  if (!data.containsKey('tuningPlans')) return null;
  final ids = <String>{};
  try {
    return (data['tuningPlans'] as List).map((raw) {
      final j = raw as Map<String, dynamic>;
      final id = j['id'] as String, name = j['name'] as String;
      final input = TuneInput(
        HorizonGame.values.byName(j['game']),
        j['car'],
        j['drive'],
        TuneType.values.byName(j['type']),
        Map<String, String>.from(j['fields']),
        Set<String>.from(j['active']),
      );
      Map<String, double> numbers(String key) =>
          (j[key] as Map<String, dynamic>).map(
            (k, v) => MapEntry(k, (v as num).toDouble()),
          );
      final rec = numbers('recommended'), edits = numbers('edits');
      final done = Set<String>.from(j['done']),
          notes = Map<String, String>.from(j['notes']);
      if (j['schema'] != 1 ||
          (j['formula'] != 1 && j['formula'] != 2) ||
          !ids.add(id) ||
          id.isEmpty ||
          name.trim().isEmpty ||
          input.car <= 0 ||
          input.drive < 0 ||
          input.drive > 2 ||
          ((input.fields['pi'] ?? '').isNotEmpty &&
              ((input.pi ?? 0) < 1 || input.pi! > 999)) ||
          input.active.any((k) => !byId.containsKey(k)) ||
          rec.isEmpty ||
          !rec.keys.toSet().containsAll([...edits.keys, ...done]) ||
          [...rec.entries, ...edits.entries].any(
            (e) =>
                !input.active.contains(e.key) ||
                !input.available(byId[e.key]!) ||
                !e.value.isFinite ||
                input.scale(e.key)?.accepts(e.value) != true,
          )) {
        throw const FormatException('Invalid tuning record');
      }
      return TunePlan._(
        id,
        name,
        j['created'],
        j['updated'],
        j['formula'],
        input,
        rec,
        notes,
        edits,
        done,
      );
    }).toList();
  } catch (_) {
    throw const FormatException('Invalid or unsupported tuning plans');
  }
}
