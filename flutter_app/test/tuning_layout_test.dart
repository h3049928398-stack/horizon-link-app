import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/car_model_years.dart';
import 'package:horizon_link/core/brand_emblem.dart';
import 'package:horizon_link/core/tuning/tuning.dart';
import 'package:horizon_link/core/workshop.dart';
import 'package:horizon_link/pages/tuning_page.dart';
import 'package:horizon_link/widgets/app_theme.dart';

const _capture = ValueKey('tuning-render');
Future<void> _shot(WidgetTester w, String name) async {
  await w.pumpAndSettle();
  // The catalog and badge are cached outside the widget tester's clock.
  for (int i = 0; i < 2; i++) {
    await w.runAsync(() => Future<void>.delayed(Duration.zero));
    await w.pumpAndSettle();
  }
  expect(w.takeException(), isNull);
  if (name.startsWith('zh-light-360')) {
    await expectLater(w, meetsGuideline(androidTapTargetGuideline));
  }
  if (Platform.environment['RENDER_TUNES'] != '1') return;
  final boundary = w.renderObject<RenderRepaintBoundary>(find.byKey(_capture));
  await w.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('../artifacts/tuning-$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

TuneInput _car() => TuneInput(
  HorizonGame.fh6,
  247,
  1,
  TuneType.drift,
  {
    'front': '52',
    'pi': '823',
    'weight': '1380',
    'power': '330',
    'frontTyre': '245/35R19',
    'rearTyre': '275/35R19',
    'tyre': 'Drift',
    for (final k in ['psiF', 'psiR']) ...{
      k: '200',
      '$k.unit': 'kPa',
      '$k.lo': '100',
      '$k.hi': '380',
      '$k.step': '1',
    },
    for (final k in ['barF', 'barR']) ...{
      k: '25',
      '$k.lo': '1',
      '$k.hi': '65',
      '$k.step': '0.1',
    },
  },
  {'psiF', 'psiR', 'barF', 'barR'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await CarCatalog.load(HorizonGame.fh6);
    await BrandEmblemCatalog.load();
    await (FontLoader(
      'Chinese',
    )..addFont(rootBundle.load('assets/chinese.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets(
    'tire size and numeric adjustment stay visible above the keyboard',
    (w) async {
      w.view.physicalSize = const Size(360, 700);
      w.view.devicePixelRatio = 1;
      addTearDown(w.view.resetPhysicalSize);
      addTearDown(w.view.resetDevicePixelRatio);
      addTearDown(w.view.resetViewInsets);
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      final car = TuneInput(HorizonGame.fh6, 0, 1, TuneType.general, {}, {});
      await w.pumpWidget(
        RepaintBoundary(
          key: _capture,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(brightness: Brightness.light),
            home: TuneForm(app, car),
          ),
        ),
      );
      await _shot(w, 'blank');
      final size = find.byKey(const ValueKey('0/frontTyre'));
      await w.ensureVisible(size);
      await w.tap(size);
      w.view.viewInsets = const FakeViewPadding(bottom: 310);
      await w.pumpAndSettle();
      await w.enterText(size, '245/35R19');
      await _shot(w, 'keyboard');
      expect(w.getBottomLeft(size).dy, lessThanOrEqualTo(390));
      w.view.resetViewInsets();
      await w.pumpAndSettle();
      final generate = find.widgetWithText(FilledButton, '生成调校方案');
      expect(w.getBottomLeft(generate).dy, lessThanOrEqualTo(700 - 26));
      expect(generate.hitTestable(), findsOneWidget);
      final input = _car();
      await w.pumpWidget(
        RepaintBoundary(
          key: _capture,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            home: TuneResult(
              app,
              TunePlan.create(input, 'Test', calculate(input)),
            ),
          ),
        ),
      );
      await w.pumpAndSettle();
      await w.tap(find.text('前胎压'));
      await w.pumpAndSettle();
      final value = find.byType(TextFormField);
      await w.tap(value);
      w.view.viewInsets = const FakeViewPadding(bottom: 310);
      await _shot(w, 'edit-keyboard');
      expect(w.getBottomLeft(value).dy, lessThanOrEqualTo(390));
      expect(find.text('确定').hitTestable(), findsOneWidget);
    },
  );

  test('model years distinguish identical Civic names across catalogs', () {
    expect(modelSuffix(HorizonGame.fh6, 3773), contains('2023'));
    expect(modelSuffix(HorizonGame.fh6, 4234), contains('2008'));
    expect(modelSuffix(HorizonGame.fh5, 1273), contains('1997'));
  });

  testWidgets('Civic quick setup takes three gear fields and linked sizes', (
    w,
  ) async {
    w.view.physicalSize = const Size(360, 760);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.resetPhysicalSize);
    addTearDown(w.view.resetDevicePixelRatio);
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    final input = TuneInput(
      HorizonGame.fh6,
      3773,
      1,
      TuneType.circuit,
      {'tyre': 'Rally', 'front': '48'},
      {'psiF', 'psiR', 'barF', 'barR', 'aeroR'},
    );
    await w.pumpWidget(
      RepaintBoundary(
        key: _capture,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(brightness: Brightness.light),
          home: TuneForm(app, input),
        ),
      ),
    );
    await _shot(w, 'quick-base');
    expect(find.textContaining('2023'), findsOneWidget);
    Future<void> enter(String k, String v) async {
      await w.enterText(find.byKey(ValueKey('0/$k')), v);
      await w.pumpAndSettle();
    }

    Future<void> open(String name) async {
      await w.ensureVisible(find.text(name));
      await w.pumpAndSettle();
      await w.tap(find.text(name));
      await w.pumpAndSettle();
    }

    await enter('frontTyre', '265/30r19');
    await open('轮胎');
    await enter('psiF', '1。9');
    await enter('psiR', '1，7');
    await _shot(w, 'quick-pressure');
    await open('防倾杆');
    await enter('barF', '30.9');
    await enter('barR', '21.5');
    await open('空气动力');
    await enter('aeroR', '153');
    await open('齿比');
    await enter('gears', '6');
    expect(find.text('填写首末挡'), findsWidgets);
    expect(find.text('6 项待补充'), findsNothing);
    await enter('first', '1');
    expect(find.text('填写最高挡'), findsWidgets);
    await enter('last', '2');
    expect(find.text('需大于最高挡比'), findsOneWidget);
    await enter('first', '4。17');
    await enter('last', '０．９０');
    expect(find.text('需大于最高挡比'), findsNothing);
    await w.tap(find.text('生成调校方案'));
    await w.pumpAndSettle();
    final plan = w.widget<TuneResult>(find.byType(TuneResult)).plan;
    expect(plan.input.fields['rearTyre'], '265/30R19');
    expect(plan.recommended.length, 11);
    expect(plan.recommended['gear2'], 3.07);
    expect(plan.input.scale('psiR')!.step, .1);
    expect(plan.input.fields['psiR'], '1.7');
    expect(plan.input.scale('aeroR')!.accepts(153), isTrue);
    expect(input.fields.containsKey('rearTyre'), isFalse);
  });

  testWidgets(
    'Civic six gears use one scale and reopen with separate final drive',
    (w) async {
      w.view.physicalSize = const Size(360, 760);
      w.view.devicePixelRatio = 1;
      addTearDown(w.view.resetPhysicalSize);
      addTearDown(w.view.resetDevicePixelRatio);
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      final t = TuneInput(HorizonGame.fh6, 4234, 1, TuneType.circuit, {
        'front': '48',
        'weight': '1310',
        'pi': '700',
        'power': '293',
        'frontTyre': '265/30R19',
        'rearTyre': '265/30R19',
        'tyre': 'Rally',
      }, {});
      await w.pumpWidget(
        RepaintBoundary(
          key: _capture,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(brightness: Brightness.light),
            home: TuneForm(app, t),
          ),
        ),
      );
      await _shot(w, 'civic-base');
      expect(find.textContaining('轮周'), findsNothing);
      Future<void> tap(String text) async {
        final target = find.text(text);
        await w.ensureVisible(target);
        await w.pumpAndSettle();
        await w.tap(target);
        await w.pumpAndSettle();
      }

      Finder field(String k) => find.byKey(ValueKey('0/$k'));
      Future<void> enter(String k, String value) async {
        await w.enterText(field(k), value);
        await w.pumpAndSettle();
      }

      await tap('齿比');
      await enter('gears', '10');
      await enter('gears', '6');
      // First and last ratios were read in FH6. Slider limits are test fixtures.
      await enter('first', '4。17');
      await enter('last', '0.90');
      expect(field('gear1.lo'), findsNothing);
      expect(find.text('4.17'), findsOneWidget);
      expect(find.text('已选 6 项'), findsWidgets);
      await _shot(w, 'civic-quick');
      await tap('默认范围  0.1–10 · 0.01');
      await enter('gear1.lo', '0.5');
      await enter('gear1.hi', '6');
      await enter('gear1.step', '0.01');
      expect(find.text('下限'), findsOneWidget);
      expect(find.text('原值'), findsNothing);
      expect(field('gear6.step'), findsNothing);
      await w.ensureVisible(find.text('齿比'));
      await _shot(w, 'civic-gears');
      await tap('最终传动比');
      expect(field('ref'), findsNothing);
      expect(field('last'), findsOneWidget);
      await enter('rpm', '6500');
      await tap('按转速');
      await tap('按参考车速');
      expect(field('rpm'), findsNothing);
      await enter('final', '3.39');
      await enter('target', '300');
      await enter('ref', '292.5');
      await tap('默认范围  1–7 · 0.01');
      await enter('final.lo', '2');
      await enter('final.hi', '5');
      await enter('final.step', '0.01');
      await w.tap(find.text('生成调校方案'));
      await _shot(w, 'civic-result');
      final p = w.widget<TuneResult>(find.byType(TuneResult)).plan;
      expect(p.recommended, {
        'final': 3.31,
        'gear1': 4.17,
        'gear2': 3.07,
        'gear3': 2.26,
        'gear4': 1.66,
        'gear5': 1.22,
        'gear6': .9,
      });
      final saved = readTunes({
        'tuningPlans': [p.json()],
      })!.single;
      expect(saved.input.scale('final')!.lo, 2);
      expect(saved.input.scale('gear6')!.lo, .5);
      expect(saved.input.fields['power'], '293');
      expect(saved.input.fields.containsKey('rpm'), isFalse);
      expect(saved.input.driveWheel, closeTo(2.016, .001));
      expect(t.active, isEmpty);
      await w.tap(find.text('分步调校'));
      await _shot(w, 'civic-step');
    },
  );

  testWidgets(
    'existing different limits and selected gears survive recalculation',
    (w) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      final t = TuneInput(
        HorizonGame.fh5,
        247,
        1,
        TuneType.general,
        {
          'gears': '3',
          'first': '4',
          'last': '1',
          'gear1.lo': '1',
          'gear1.hi': '5',
          'gear1.step': '0.1',
          'gear3.lo': '0.5',
          'gear3.hi': '3',
          'gear3.step': '0.05',
        },
        {'gear1', 'gear3'},
      );
      await w.pumpWidget(MaterialApp(home: TuneForm(app, t)));
      await w.pumpAndSettle();
      await w.ensureVisible(find.text('齿比'));
      await w.tap(find.text('齿比'));
      await w.pumpAndSettle();
      expect(find.byKey(const ValueKey('0/gear3.step')), findsOneWidget);
      await w.tap(find.text('生成调校方案'));
      await w.pumpAndSettle();
      final p = w.widget<TuneResult>(find.byType(TuneResult)).plan;
      expect(p.input.fields, t.fields);
      expect(p.recommended, {'gear1': 4, 'gear3': 1});
    },
  );

  testWidgets(
    'RPM-only final drive does not require individual ratios or a baseline',
    (w) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      final t = TuneInput(
        HorizonGame.fh6,
        4234,
        1,
        TuneType.circuit,
        {
          'rearTyre': '265/30R19',
          'target': '300',
          'last': '0.90',
          'rpm': '6500',
          'final.lo': '2',
          'final.hi': '5',
          'final.step': '0.01',
        },
        {'final'},
      );
      await w.pumpWidget(MaterialApp(home: TuneForm(app, t)));
      await w.pumpAndSettle();
      await w.ensureVisible(find.text('齿比'));
      await w.tap(find.text('齿比'));
      await w.pumpAndSettle();
      expect(find.text('原值'), findsNothing);
      expect(find.text('功率 kW'), findsNothing);
      expect(find.byKey(const ValueKey('0/ref')), findsNothing);
      expect(find.byKey(const ValueKey('0/rpm')), findsOneWidget);
      await w.tap(find.text('生成调校方案'));
      await w.pumpAndSettle();
      expect(w.widget<TuneResult>(find.byType(TuneResult)).plan.recommended, {
        'final': 2.91,
      });
    },
  );

  for (final (language, brightness, width, height, scale) in [
    ('zh', Brightness.light, 360.0, 760.0, 1.0),
    ('zh', Brightness.dark, 390.0, 844.0, 1.0),
    ('en', Brightness.light, 320.0, 650.0, 1.7),
    ('zh', Brightness.dark, 320.0, 640.0, 2.0),
    ('en', Brightness.dark, 680.0, 360.0, 1.0),
  ]) {
    final name = '$language-${brightness.name}-${width.toInt()}';
    testWidgets('tuning input and checklist fit $name at $scale', (w) async {
      w.view.physicalSize = Size(width, height);
      w.view.devicePixelRatio = 1;
      addTearDown(w.view.resetPhysicalSize);
      addTearDown(w.view.resetDevicePixelRatio);
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      Future<void> show(Widget home) => w.pumpWidget(
        RepaintBoundary(
          key: _capture,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            locale: Locale(language),
            supportedLocales: const [Locale('zh'), Locale('en')],
            localizationsDelegates: const [
              AppCopy.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: buildTheme(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: scale > 1,
              ),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      final car = _car();
      final p = TunePlan.create(
        car,
        language == 'zh' ? '山路漂移方案' : 'Mountain drift setup',
        calculate(car),
      );
      p.done.add('psiF');
      p.change('psiR', 210);
      await show(TuningPage(app));
      await _shot(w, '$name-empty');
      await w.runAsync(() async {
        final code = (await CarCatalog.load(car.game))[car.car]!.brandIcon;
        await precacheImage(
          AssetImage('assets/brands/$code.png'),
          w.element(find.byType(TuningPage)),
        );
      });
      await app.storeTune(p);
      await show(TuningPage(app));
      await _shot(w, '$name-library');
      expect(find.text(p.name), findsOneWidget);
      expect(find.textContaining('2000GT'), findsOneWidget);
      await show(TuneForm(app, car));
      await _shot(w, '$name-form');
      final generate = find.text(localize('生成调校方案', language));
      expect(generate.hitTestable(), findsOneWidget);
      final tires = find.text(localize('轮胎', language));
      await w.ensureVisible(tires);
      await w.pumpAndSettle();
      await w.tap(tires);
      await _shot(w, '$name-controls');
      expect(find.byKey(const ValueKey('0/psiR')), findsOneWidget);
      await show(TuneResult(app, p, saved: true));
      await _shot(w, '$name-result');
      final step = find.text(localize('分步调校', language));
      await w.ensureVisible(step);
      await w.pumpAndSettle();
      await w.tap(step);
      await _shot(w, '$name-step');
      expect(
        find.text(localize('前胎压', language)).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.text(localize('下一项', language)).hitTestable(),
        findsOneWidget,
      );
      final pressure = find.text(localize('后胎压', language));
      await w.scrollUntilVisible(
        pressure,
        110,
        scrollable: find.byType(Scrollable).first,
      );
      await w.pumpAndSettle();
      await w.tap(pressure);
      await _shot(w, '$name-edit');
      expect(find.byType(TextFormField), findsOneWidget);
    });
  }
}
