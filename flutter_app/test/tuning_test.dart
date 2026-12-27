import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/backup.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/tuning/tuning.dart';
import 'package:horizon_link/core/workshop.dart';
import 'package:horizon_link/pages/tuning_page.dart';
import 'package:horizon_link/pages/workshop_page.dart';
import 'package:horizon_link/services/workshop.dart';

TuneInput sample([
  HorizonGame g = HorizonGame.fh6,
  int drive = 1,
  TuneType type = TuneType.general,
]) {
  final t = TuneInput(g, 1034, drive, type, {
    'front': '55',
    'pi': '823',
    'gears': '3',
    'first': '4',
    'last': '1',
    'rpm': '6000',
    'frontTyre': '225/50R16',
    'rearTyre': '225/50R16',
    'target': '200',
  }, {});
  for (final i in items.where(t.available)) {
    final k = i.id;
    t.active.add(k);
    t.fields.addAll({k: '50', '$k.lo': '0', '$k.hi': '100', '$k.step': '1'});
    if (i.group == 1) {
      t.fields.addAll({
        k: '4',
        '$k.lo': '0.1',
        '$k.hi': '6',
        '$k.step': '0.01',
      });
    }
  }
  return t;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final g in HorizonGame.values) {
    for (final d in [0, 1, 2]) {
      for (final type in TuneType.values) {
        test('${g.name} ${drives[d]} ${type.name}', () {
          final t = sample(g, d, type);
          final r = calculate(t).values;
          expect(r.length, t.active.length);
          expect(r.containsKey('accF'), d != 1);
          expect(r.containsKey('accR'), d != 0);
          expect(r.containsKey('center'), d == 2);
          expect(r['final'], 3.57);
          expect(r['gear2'], 2);
          expect(r['barR'], [52, 48, 50, 48, 50, 50, 45, 52][type.index]);
          expect(r['heightF'], [50, 50, 50, 55, 50, 50, 55, 48][type.index]);
          expect(
            r['aeroR'],
            type == TuneType.wangan
                ? 48
                : type == TuneType.circuit
                ? 52
                : 50,
          );
          expect(
            r[d == 0 ? 'accF' : 'accR'],
            type == TuneType.drag || type == TuneType.drift && d != 0
                ? 51
                : type == TuneType.rain
                ? 49
                : 50,
          );
          expect(calculate(t.copy()).values, r);
          for (final e in r.entries) {
            expect(t.scale(e.key)!.accepts(e.value), isTrue);
          }
        });
      }
    }
  }
  test(
    'missing, locked, invalid and clipped inputs stay isolated for every group',
    () {
      for (final i in items) {
        final t = sample(HorizonGame.fh5, 2), k = i.id;
        t.fields.remove('$k.lo');
        expect(calculate(t).values.containsKey(k), isFalse);
        t.fields['$k.lo'] = 'NaN';
        expect(calculate(t).values.containsKey(k), isFalse);
        t.fields['$k.step'] = '0';
        expect(t.scale(k), isNull);
        t.active.remove(k);
        expect(calculate(t).reasons.containsKey(k), isFalse);
      }
      const s = Scale(-1, 1, .3);
      expect(s.snap(2), .8);
      expect(s.snap(-2), -1);
      expect(s.accepts(.71), isFalse);
      final t = sample()..type = TuneType.circuit;
      t.fields.addAll({
        'springF': '',
        'springF.lo': '60',
        'springF.hi': '160',
        'barF': '100',
        'gears': '1',
        'rearTyre': '',
        'ref': '180',
      });
      final r = calculate(t);
      expect(r.values['springF'], 115);
      expect(r.values['barF'], 100);
      expect(r.values.containsKey('gear1'), isFalse);
      expect(r.values['final'], 3.6);
    },
  );
  test(
    'backup roundtrip, edit, reset, independent drafts and old backup',
    () async {
      final a = AppController(persist: false, tick: false)..ready = true;
      addTearDown(a.dispose);
      final t = sample(), p = TunePlan.create(t, 'A', calculate(t));
      p.done.addAll(['barR', 'barF']);
      p.change('barF', 45);
      await a.storeTune(p);
      p.reset();
      expect(p.value('barF'), 50);
      final restored = readTunes(parseUserBackup(a.exportBackup()))!.single;
      expect(restored.value('barF'), 45);
      expect(restored.done, {'barR'});
      final old = jsonDecode(a.exportBackup()) as Map<String, dynamic>;
      old.remove('tuningPlans');
      await a.restoreBackup(jsonEncode(old));
      expect(a.tuningPlans.single.value('barF'), 45);
      final fork = restored.copy(fork: true)..name = 'B';
      await a.storeTune(fork);
      expect(a.tuningPlans.length, 2);
      await a.storeTune(fork, remove: true);
      expect(a.tuningPlans.single.name, 'A');
      for (final patch in [
        {'formula': 99},
        {'game': 'fh4'},
        {
          'edits': {'barF': 999},
        },
        {'drive': 9},
      ]) {
        old['tuningPlans'] = [
          {...p.json(), ...patch},
        ];
        expect(() => parseUserBackup(jsonEncode(old)), throwsFormatException);
      }
    },
  );
  test('wheel selection, legacy values and pressure estimates', () {
    final t = sample();
    t.fields.addAll({
      'wheel': '8',
      'frontTyre': '245/35R19',
      'rearTyre': '275/35R19',
      'tyre': 'Drift',
      'psiF.step': '0.01',
      'psiR.step': '0.01',
    });
    expect(t.frontWheel, closeTo(2.0549, .001));
    expect(t.rearWheel, closeTo(2.1209, .001));
    expect(t.driveWheel, t.rearWheel);
    expect(calculate(t).values['final'], 3.82);
    expect(calculate(t).values['psiF'], 49.95);
    expect(calculate(t).values['psiR'], 50.12);
    t.drive = 0;
    expect(calculate(t).values['final'], 3.70);
    t.drive = 2;
    expect(calculate(t).values['final'], 3.76);
    t.fields.remove('frontTyre');
    expect(calculate(t).values['final'], isNull);
    t.fields['tyre'] = 'Drag';
    t.fields['psiF.unit'] = 'psi';
    expect(calculate(t).values['psiF'], 47.10);
    final p = TunePlan.create(t, 'test', calculate(t));
    expect(p.input.fields.containsKey('wheel'), isFalse);
    expect(
      readTunes({
        'tuningPlans': [p.json()..['formula'] = 1],
      })!.single.version,
      1,
    );
  });
  test('weight reference, rpm and incompatible gears', () {
    final t = sample();
    t.fields.addAll({'referenceWeight': '1500', 'weight': '1200'});
    final r = calculate(t);
    expect(r.values['springF'], 40);
    expect(r.reasons['gear2'], contains('3000 rpm'));
    expect(r.reasons['final'], contains('200.0 km/h'));
    t.fields['gear2.hi'] = '0.9';
    t.fields['gear2'] = '';
    expect(calculate(t).values.containsKey('gear2'), isFalse);
  });
  test('failed write does not replace saved plan', () async {
    final a = AppController(
      tick: false,
      writeData: (_) => throw StateError('full'),
    )..ready = true;
    addTearDown(a.dispose);
    final t = sample();
    await expectLater(
      a.storeTune(TunePlan.create(t, 'A', calculate(t))),
      throwsStateError,
    );
    expect(a.tuningPlans, isEmpty);
  });
  testWidgets('list, step, edit and reset share one state', (w) async {
    final a = AppController(persist: false, tick: false);
    addTearDown(a.dispose);
    final t = sample()..active.retainAll(['barF', 'barR', 'springF']);
    final p = TunePlan.create(t, 'A', calculate(t));
    await w.pumpWidget(MaterialApp(home: TuneResult(a, p)));
    await w.pumpAndSettle();
    await w.tap(find.text('分步调校'));
    await w.pumpAndSettle();
    await w.tap(find.byType(Checkbox).first);
    await w.pumpAndSettle();
    expect(p.done, {'barF'});
    await w.tap(find.text('前防倾杆'));
    await w.pumpAndSettle();
    await w.enterText(find.byType(TextFormField), '45');
    await w.tap(find.text('确定'));
    await w.pumpAndSettle();
    expect(p.done, isEmpty);
    expect(p.value('barF'), 45);
    await w.tap(find.text('下一项'));
    await w.pumpAndSettle();
    expect(find.text('前弹簧'), findsOneWidget);
    await w.tap(find.text('完整列表'));
    await w.pumpAndSettle();
    expect(find.textContaining('原推荐'), findsOneWidget);
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('generate, save and reopen on $platform', (w) async {
      final a = AppController(persist: false, tick: false);
      addTearDown(a.dispose);
      await w.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => w.binding.setSurfaceSize(null));
      final t = sample()..active.retainAll(['barF', 'barR']);
      await w.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: TuneForm(a, t),
        ),
      );
      await w.pumpAndSettle();
      await w.scrollUntilVisible(
        find.text('生成调校方案'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await w.pumpAndSettle();
      await w.tap(find.text('生成调校方案'));
      await w.pumpAndSettle();
      expect(find.text('完整列表'), findsOneWidget);
      await w.tap(find.byTooltip('保存方案'));
      await w.pumpAndSettle();
      await w.tap(find.text('保存'));
      await w.pumpAndSettle();
      expect(a.tuningPlans.single.recommended['barF'], 50);
      await w.pumpWidget(MaterialApp(home: TuningPage(a)));
      await w.pumpAndSettle();
      await w.tap(find.text(a.tuningPlans.single.name));
      await w.pumpAndSettle();
      expect(find.text('前防倾杆'), findsOneWidget);
    });
  }
  testWidgets('tire sizes and compound survive generation', (w) async {
    final a = AppController(persist: false, tick: false);
    addTearDown(a.dispose);
    final t = sample();
    t.fields['tyre'] = 'Street';
    await w.pumpWidget(MaterialApp(home: TuneForm(a, t)));
    await w.pumpAndSettle();
    final front = find.byKey(const ValueKey('0/frontTyre'));
    await w.enterText(front, 'bad');
    await w.pump();
    expect(find.text('规格格式有误'), findsOneWidget);
    await w.enterText(front, '245、35r19');
    await w.enterText(find.byKey(const ValueKey('0/rearTyre')), '275/35R19');
    await w.pumpAndSettle();
    await w.ensureVisible(find.text('街道胎'));
    await w.pumpAndSettle();
    await w.tap(find.text('街道胎'));
    await w.pumpAndSettle();
    await w.tap(find.text('运动胎').last);
    await w.pumpAndSettle();
    await w.scrollUntilVisible(
      find.text('生成调校方案'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await w.pumpAndSettle();
    await w.tap(find.text('生成调校方案'));
    await w.pumpAndSettle();
    final plan = w.widget<TuneResult>(find.byType(TuneResult)).plan;
    final fields = readTunes({
      'tuningPlans': [plan.json()],
    })!.single.input.fields;
    expect(fields['frontTyre'], '245/35R19');
    expect(fields['rearTyre'], '275/35R19');
    expect(fields['tyre'], 'Sport');
  });
  testWidgets('open accordion and add sliders dynamically', (w) async {
    final a = AppController(persist: false, tick: false);
    addTearDown(a.dispose);
    await w.binding.setSurfaceSize(const Size(360, 715));
    addTearDown(() => w.binding.setSurfaceSize(null));
    final t = sample()..active.clear();
    await w.pumpWidget(MaterialApp(home: TuneForm(a, t)));
    await w.pumpAndSettle();
    await w.ensureVisible(find.text('防倾杆'));
    await w.pumpAndSettle();
    await w.tap(find.text('防倾杆'));
    await w.pumpAndSettle();
    await w.tap(find.text('前防倾杆'));
    await w.pumpAndSettle();
    await w.enterText(find.byKey(const ValueKey('0/barF')), '25');
    await w.pumpAndSettle();
    expect(find.text('25'), findsOneWidget);
  });
  testWidgets(
    'invalid inputs navigate to the field and corrections clear the error',
    (w) async {
      final a = AppController(persist: false, tick: false);
      addTearDown(a.dispose);
      await w.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => w.binding.setSurfaceSize(null));
      final t = sample()..active.retainAll(['barF']);
      t.fields.addAll({'front': '101', 'gears': '12'});
      await w.pumpWidget(MaterialApp(home: TuneForm(a, t)));
      await w.pumpAndSettle();
      final generate = find.text('生成调校方案');
      await w.ensureVisible(find.text('差速器'));
      await w.pumpAndSettle();
      await w.tap(generate);
      await w.pumpAndSettle();
      final front = find.byKey(const ValueKey('0/front'));
      expect(front.hitTestable(), findsOneWidget);
      expect(find.text('配重需在 0% 与 100% 之间'), findsOneWidget);
      await w.enterText(front, '52');
      await w.pumpAndSettle();
      expect(find.text('配重需在 0% 与 100% 之间'), findsNothing);
      await w.tap(generate);
      await w.pumpAndSettle();
      final gears = find.byKey(const ValueKey('0/gears'));
      expect(gears.hitTestable(), findsOneWidget);
      expect(find.text('挡数需为 1–10 的整数'), findsOneWidget);
      await w.enterText(gears, '6');
      await w.tap(generate);
      await w.pumpAndSettle();
      expect(find.byType(TuneResult), findsOneWidget);
    },
  );

  testWidgets(
    'use front tire and scale explicitly, preserve the rear baseline',
    (w) async {
      final a = AppController(persist: false, tick: false);
      addTearDown(a.dispose);
      final t = TuneInput(
        HorizonGame.fh6,
        247,
        1,
        TuneType.drift,
        {
          'frontTyre': '245/35R19',
          'tyre': 'Drift',
          'psiF': '200',
          'psiF.unit': 'kPa',
          'psiF.lo': '100',
          'psiF.hi': '380',
          'psiF.step': '1',
          'psiR': '205',
        },
        {'psiF', 'psiR'},
      );
      await w.pumpWidget(MaterialApp(home: TuneForm(a, t)));
      await w.pumpAndSettle();
      final copy = find.text('后轮同前轮');
      await w.ensureVisible(copy);
      await w.tap(copy);
      await w.pumpAndSettle();
      expect(find.byKey(const ValueKey('0/rearTyre')), findsNothing);
      expect(find.widgetWithText(TextButton, '已选 2 项'), findsOneWidget);
      await w.ensureVisible(find.text('轮胎'));
      await w.pumpAndSettle();
      await w.tap(find.text('轮胎'));
      await w.pumpAndSettle();
      expect(find.text('与前轴共用  100–380 · 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('0/psiR.lo')), findsNothing);
      await w.tap(find.text('生成调校方案'));
      await w.pumpAndSettle();
      final p = w.widget<TuneResult>(find.byType(TuneResult)).plan;
      expect(p.input.fields['rearTyre'], '245/35R19');
      expect(p.input.fields['psiR.unit'], 'kPa');
      expect(p.input.fields['psiR'], '205');
      expect(p.recommended['psiR'], 220);
      expect(t.fields.containsKey('rearTyre'), isFalse);
      expect(t.fields.containsKey('psiR.unit'), isFalse);
    },
  );

  testWidgets(
    'partial rear input is not overwritten and other items remain usable',
    (w) async {
      final a = AppController(persist: false, tick: false);
      addTearDown(a.dispose);
      final t = sample()..active.retainAll(['barF', 'barR']);
      t.fields.remove('barR.hi');
      await w.pumpWidget(MaterialApp(home: TuneForm(a, t)));
      await w.pumpAndSettle();
      expect(
        w.widget<FilterChip>(find.widgetWithText(FilterChip, '后轮同前轮')).selected,
        isFalse,
      );
      await w.tap(find.widgetWithText(TextButton, '1 项待补充'));
      await w.pumpAndSettle();
      expect(find.text('沿用前轴范围和步长'), findsNothing);
      await w.tap(find.text('生成调校方案'));
      await w.pumpAndSettle();
      final p = w.widget<TuneResult>(find.byType(TuneResult)).plan;
      expect(p.recommended.keys, ['barF']);
      expect(p.notes['barR'], '补充有效上下限和步长');
      expect(p.input.fields['barR.lo'], '0');
      await w.tap(find.text('待补充 · 1'));
      await w.pumpAndSettle();
      await w.ensureVisible(find.text('后防倾杆'));
      await w.tap(find.text('后防倾杆'));
      await w.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('0/barR.hi')).hitTestable(),
        findsOneWidget,
      );
      expect(p.input.fields['barR.hi'], isNull);
    },
  );

  testWidgets(
    'steps resume unfinished group and edits respect non-zero scale origin',
    (w) async {
      final a = AppController(persist: false, tick: false);
      addTearDown(a.dispose);
      final t = sample()..active.retainAll(['barF', 'springF']);
      t.fields.addAll({
        'springF': '1.1',
        'springF.lo': '1.1',
        'springF.hi': '1.6',
        'springF.step': '0.2',
      });
      final p = TunePlan.create(t, 'A', calculate(t));
      p.done.add('barF');
      await w.pumpWidget(MaterialApp(home: TuneResult(a, p)));
      await w.pumpAndSettle();
      await w.tap(find.text('分步调校'));
      await w.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await w.tap(find.byType(Checkbox));
      await w.pumpAndSettle();
      await w.tap(find.text('前弹簧'));
      await w.pumpAndSettle();
      IconButton button(String tip) => w.widget<IconButton>(
        find.byWidgetPredicate((e) => e is IconButton && e.tooltip == tip),
      );
      expect(button('减少一格').onPressed, isNull);
      await w.tap(find.byTooltip('增加一格'));
      await w.pumpAndSettle();
      await w.tap(find.byTooltip('增加一格'));
      await w.pumpAndSettle();
      expect(button('增加一格').onPressed, isNull);
      expect(find.text('1.5'), findsOneWidget);
      await w.enterText(find.byType(TextFormField), '1.6');
      await w.tap(find.text('确定'));
      await w.pumpAndSettle();
      expect(find.text('请按范围和步长填写'), findsOneWidget);
      await w.enterText(find.byType(TextFormField), '1.3');
      await w.tap(find.text('确定'));
      await w.pumpAndSettle();
      expect(p.value('springF'), 1.3);
      expect(p.recommended['springF'], 1.1);
      expect(p.done, {'barF'});
      await w.tap(find.text('前弹簧'));
      await w.pumpAndSettle();
      await w.tap(find.text('恢复推荐'));
      await w.pumpAndSettle();
      expect(p.edits, isEmpty);
      expect(p.done, {'barF'});
    },
  );

  testWidgets('blank tune name explains why save is blocked', (w) async {
    final a = AppController(persist: false, tick: false);
    addTearDown(a.dispose);
    final t = sample()..active.retainAll(['barF']);
    final p = TunePlan.create(t, 'A', calculate(t));
    await w.pumpWidget(MaterialApp(home: TuneResult(a, p)));
    await w.pumpAndSettle();
    await w.tap(find.byTooltip('保存方案'));
    await w.pumpAndSettle();
    await w.enterText(find.byType(TextFormField), '  ');
    await w.tap(find.text('保存'));
    await w.pumpAndSettle();
    expect(find.text('请输入方案名称'), findsOneWidget);
    expect(a.tuningPlans, isEmpty);
    await w.enterText(find.byType(TextFormField), '  Trial  ');
    await w.testTextInput.receiveAction(TextInputAction.done);
    await w.pumpAndSettle();
    expect(a.tuningPlans.single.name, 'Trial');
  });

  testWidgets('fresh workshop submission prefilled without code', (w) async {
    final api = WorkshopMock();
    addTearDown(api.dispose);
    await api.send('13800000000');
    await api.login('13800000000', '123456');
    await w.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => postTune(c, api, HorizonGame.fh6, 1034, (
                name: 'Trial',
                type: TuneType.drag,
                pi: 823,
              )),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await w.tap(find.text('open'));
    await w.pumpAndSettle();
    expect(find.text('Trial'), findsOneWidget);
    expect(find.text('823'), findsOneWidget);
    expect(find.byKey(const ValueKey('分享代码')), findsOneWidget);
    expect(Rules.code(''), isNull);
    expect(Rules.code('123'), isNull);
    expect(Rules.code('012345678'), '012345678');
  });
}
