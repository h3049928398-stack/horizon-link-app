import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/brand_emblem.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/workshop.dart';
import 'package:horizon_link/pages/data_page.dart';
import 'package:horizon_link/pages/workshop_page.dart';
import 'package:horizon_link/services/workshop.dart';
import 'package:horizon_link/services/workshop_image.dart';

import 'package:horizon_link/widgets/app_theme.dart';
import 'package:horizon_link/widgets/brand_emblem.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Future.wait(HorizonGame.values.map(CarCatalog.load));
    await BrandEmblemCatalog.load();
  });
  const game = HorizonGame.fh6;

  testWidgets('favorites guest saves, reopens and removes a work', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    final api = _GalleryMock();
    await t.pumpWidget(
      MaterialApp(home: WorkshopPage(game: game, api: api, app: app)),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Tune 1'));
    await t.tap(find.text('Tune 1'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('收藏作品'));
    await t.pumpAndSettle();
    expect(find.byTooltip('取消收藏'), findsOneWidget);
    expect(app.settings.workshopFavorites, ['1']);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: WorkshopProfile(game: game, api: api, app: app)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('我的收藏'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tune 1'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('取消收藏'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('暂无收藏'), findsOneWidget);
    expect(app.settings.workshopFavorites, isEmpty);
  });

  testWidgets('favorites support FH5 liveries in English', (t) async {
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    final api = WorkshopMock();
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [AppCopy.delegate],
        home: WorkshopPage(game: HorizonGame.fh5, api: api, app: app),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Livery').first);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('海岸蓝'));
    await t.pumpAndSettle();
    await t.tap(find.text('海岸蓝'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Add to favorites'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);
    final saved = await api.detail(app.settings.workshopFavorites.single);
    expect(saved.draft.kind, Kind.livery);
    expect(saved.draft.game, HorizonGame.fh5);
  });

  testWidgets('favorites respect workshop closure and refresh', (t) async {
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    app.settings.workshopFavorites.addAll(['1', '3']);
    final api = _AvailabilityMock();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkshopProfile(game: game, api: api, app: app)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('我的收藏'));
    await t.pumpAndSettle();
    expect(api.details, 0);
    expect(find.text('创意工坊暂未开放'), findsOneWidget);
    api.open = true;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(api.checks, 2);
    expect(api.details, 2);
    expect(find.text('Tune 1'), findsOneWidget);
    expect(find.text('Tune 3'), findsOneWidget);
    api.open = false;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('Tune 1'), findsNothing);
    expect(api.details, 2);
    expect(app.settings.workshopFavorites, ['1', '3']);
  });

  testWidgets('favorites retry and missing removal keep other works', (t) async {
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    app.settings.workshopFavorites.addAll(['1', '2', '3']);
    final api = _FavoritesMock();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkshopProfile(game: game, api: api, app: app)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('我的收藏'));
    await t.pumpAndSettle();
    expect(find.text('作品已不可用'), findsOneWidget);
    expect(find.text(_longTitle), findsNothing);
    expect(find.text('Tune 3'), findsOneWidget);
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(find.text('Tune 1'), findsOneWidget);
    await t.tap(find.text('移除收藏'));
    await t.pumpAndSettle();
    expect(app.settings.workshopFavorites, ['1', '3']);
    expect(
      t.getTopLeft(find.text('Tune 1')).dx,
      lessThan(t.getTopLeft(find.text('Tune 3')).dx),
    );
  });

  testWidgets('gallery aligns 16:9 covers and cards at 320dp large text', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 1080));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _GalleryMock();
    addTearDown(api.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        locale: const Locale('en'),
        localizationsDelegates: const [AppCopy.delegate],
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 1080),
            textScaler: TextScaler.linear(1.5),
          ),
          child: WorkshopPage(game: game, api: api),
        ),
      ),
    );
    await t.pumpAndSettle();
    // The car and then emblem catalogs resolve outside the test clock.
    for (var i = 0; i < 2; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
    }
    expect(
      t.renderObject<RenderParagraph>(find.text('Workshop')).didExceedMaxLines,
      isFalse,
    );
    final cards = ['Tune 1', _longTitle, 'Tune 3']
        .map((title) => t.getRect(_card(title)))
        .toList()
      ..sort((a, b) => a.top == b.top
          ? a.left.compareTo(b.left)
          : a.top.compareTo(b.top));
    final [left, right, last] = cards;
    expect(right.top, left.top);
    expect(right.left - left.right, 12);
    expect(right.size, left.size);
    expect(last.size, left.size);
    expect(last.left, left.left);
    expect(last.top, greaterThan(left.bottom));
    final cover = t.getRect(_cover('Tune 1'));
    expect(t.getSize(_cover(_longTitle)), cover.size);
    expect(t.getSize(_cover('Tune 3')), cover.size);
    expect(
      find.descendant(
        of: _card('Tune 1'),
        matching: find.byWidgetPredicate(
          (w) => w is BrandEmblem && w.code == 'TOY' && w.dark,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _card('Tune 3'),
        matching: find.byIcon(Icons.tune_rounded),
      ),
      findsOneWidget,
    );
    for (final mark in [
      'PI S1 795',
      'Featured work',
      'Official creator',
      'Featured tuner',
      'Featured painter',
    ]) {
      expect(find.bySemanticsLabel(RegExp(mark)), findsOneWidget);
    }
    expect(t.getSize(find.text(_longAuthor)).width, greaterThan(60));
    expect(cover.width, left.width);
    expect(cover.width / cover.height, closeTo(16 / 9, .001));
    expect(t.getTopLeft(find.text('Tune 1')).dy, greaterThan(cover.bottom));
    final authorOffsets = [
      for (final (title, author) in [
        ('Tune 1', 'Pilot 1'),
        (_longTitle, _longAuthor),
      ])
        t.getTopLeft(find.text(author)).dy - t.getRect(_card(title)).top,
    ];
    expect(authorOffsets.first, closeTo(authorOffsets.last, .001));
    expect(find.text('Notes 1'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(_longAuthor)), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Toyota 2000GT')), findsWidgets);
    await t.tap(find.byTooltip('Switch to list view'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Switch to grid view'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('gallery holds cover bounds while thumbnails load or fail', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final loaded = Completer<Uint8List>();
    final failed = Completer<Uint8List>();
    final requests = <String>[];
    final pixel = base64Decode(_pixel);
    Future<Uint8List> load(String variant, [Completer<Uint8List>? pending]) {
      requests.add(variant);
      return pending?.future ?? Future.value(pixel);
    }

    final api = _GalleryMock(
      photos: {
        1: [
          Preview.remote(
            'first',
            null,
            thumbnail: () => load('thumb', loaded),
            load: () => load('preview'),
            hd: () => load('hd'),
          ),
          Preview.remote(
            'second',
            null,
            thumbnail: () => load('extra thumb'),
            load: () => load('second preview'),
          ),
        ],
        2: [Preview.remote('legacy', null, load: () => load('legacy', failed))],
        3: [
          Preview.remote(
            'invalid-url',
            null,
            thumbnail: () => throw const FormatException(),
            load: () => load('unused preview'),
          ),
        ],
      },
    );
    addTearDown(api.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: WorkshopPage(game: game, api: api),
      ),
    );
    await t.pump();
    await t.pump();
    expect(requests, unorderedEquals(['thumb', 'legacy']));
    expect(find.byType(CircularProgressIndicator), findsNWidgets(2));

    void expectBelowBadges(Finder indicator) {
      final marked = _card(_longTitle);
      final status = t.getRect(find.descendant(of: marked, matching: indicator));
      final badges = find.descendant(
        of: marked,
        matching: find.byWidgetPredicate(
          (w) => w is Image || w is Icon && w.icon == Icons.star_rounded,
        ),
      );
      expect(badges, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        expect(status.top, greaterThan(t.getRect(badges.at(i)).bottom));
      }
    }

    expectBelowBadges(find.byType(CircularProgressIndicator));
    final card = t.getRect(_card('Tune 1'));
    final cover = t.getRect(_cover('Tune 1'));
    final failedCover = t.getRect(_cover(_longTitle));
    expect(failedCover.size, cover.size);
    expect(t.getSize(_card('Tune 3')), card.size);
    expect(t.getSize(_cover('Tune 3')), cover.size);

    await t.runAsync(
      () => precacheImage(MemoryImage(pixel), t.element(_card('Tune 1'))),
    );
    loaded.complete(pixel);
    failed.completeError(StateError('offline'));
    await t.pumpAndSettle();
    final photos = find.byWidgetPredicate(
      (w) => w is Image && w.image is MemoryImage,
    );
    final thumbnail = t.widget<Image>(photos);
    expect(thumbnail.fit, BoxFit.cover);
    expect(thumbnail.alignment, Alignment.center);
    final raw = find.descendant(of: photos, matching: find.byType(RawImage));
    expect(t.widget<RawImage>(raw).image, isNotNull);
    expect(t.getRect(photos), cover);
    expect(t.getRect(_card('Tune 1')), card);
    expect(t.getRect(_cover(_longTitle)), failedCover);
    expect(t.getSize(_card(_longTitle)), card.size);
    expect(find.bySemanticsLabel(RegExp('图片加载失败')), findsNWidgets(2));
    expectBelowBadges(find.byIcon(Icons.broken_image_outlined));
    expect(requests, unorderedEquals(['thumb', 'legacy']));
    await t.tap(photos);
    await t.pumpAndSettle();
    expect(requests.skip(2), ['preview', 'second preview']);
    expect(t.widgetList<Image>(photos).map((w) => w.fit), [
      BoxFit.contain,
      BoxFit.contain,
    ]);
    await t.tap(photos.first);
    await t.pumpAndSettle();
    expect(requests.last, 'hd');
    final hd = find.descendant(
      of: find.byType(InteractiveViewer),
      matching: photos,
    );
    expect(t.widget<Image>(hd).fit, BoxFit.contain);
    await t.tap(
      find.descendant(of: find.byType(Dialog), matching: find.byType(BackButton)),
    );
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切换至单列'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Tune 1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(t.widget<Image>(photos).fit, BoxFit.contain);
    expect(requests, isNot(contains('extra thumb')));
  });

  testWidgets('gallery reuses pending and loaded thumbnails until requery', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final pending = Completer<Uint8List>();
    final pixel = base64Decode(_pixel);
    var first = 0, legacy = 0;
    final api = _GalleryMock(
      photos: {
        1: [
          Preview.remote(
            'same-id',
            null,
            thumbnail: () {
              first++;
              return pending.future;
            },
          ),
        ],
        2: [
          Preview.remote(
            'same-id',
            null,
            load: () async {
              if (++legacy == 1) throw StateError('offline');
              return pixel;
            },
          ),
        ],
      },
    );
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pump();
    await t.pump();
    expect((first, legacy), (1, 1));
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    await t.tap(find.byTooltip('切换至单列'));
    await t.pump();
    expect((first, legacy), (1, 2));
    pending.complete(pixel);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切换至双列'));
    await t.pumpAndSettle();
    expect((first, legacy), (1, 2));
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
      findsNWidgets(2),
    );
    expect(api.requests, [('', null)]);
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    expect((first, legacy), (2, 3));
  });

  testWidgets('gallery switching preserves search and appends to odd rows', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _GalleryMock();
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Tune');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(find.byTooltip('切换至单列'), findsOneWidget);
    await t.tap(find.byTooltip('切换至单列'));
    await t.pumpAndSettle();
    expect(find.text('Notes 1'), findsOneWidget);
    expect(t.getSize(_card('Tune 1')).width, 350);
    await t.tap(find.byTooltip('切换至双列'));
    await t.pumpAndSettle();
    expect(find.text('Tune'), findsOneWidget);
    expect(api.requests, [('', null), ('Tune', null)]);
    final before = t.getRect(_card('Tune 3'));
    await t.tap(find.text('加载更多'));
    await t.pumpAndSettle();
    expect(api.requests.last, ('Tune', 'next'));
    expect(t.getRect(_card('Tune 3')), before);
    final next = t.getRect(_card('Tune 4'));
    expect(next.size, before.size);
    expect(next.top, before.top);
    expect(next.left, greaterThan(before.right));
    expect(find.text('加载更多'), findsNothing);
    await t.tap(find.byTooltip('切换至单列'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切换至双列'));
    await t.pumpAndSettle();
    expect(find.text('Tune 4'), findsOneWidget);
    expect(api.requests, [('', null), ('Tune', null), ('Tune', 'next')]);
  });

  testWidgets('gallery separates copy from details for share codes and IDs', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _GalleryMock();
    addTearDown(api.dispose);
    final messenger = t.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    expect(find.text('Notes 1'), findsNothing);
    for (final (title, label, code, notes) in [
      ('Tune 1', '复制分享代码', '012345671', 'Notes 1'),
      (_longTitle, '复制游戏 ID', 'Road Pilot#1', 'Notes 2'),
    ]) {
      final copy = find.descendant(
        of: _card(title),
        matching: find.byTooltip(label),
      );
      await t.ensureVisible(_card(title));
      await t.pumpAndSettle();
      final target = find.ancestor(of: copy, matching: find.byType(IconButton));
      expect(t.getSize(target).shortestSide, greaterThanOrEqualTo(48));
      final action = isSemantics(isButton: true, hasTapAction: true);
      expect(t.getSemantics(target), action);
      expect(t.getSemantics(find.text(title)), action);
      await t.tap(copy);
      await t.pumpAndSettle();
      expect(copied, code);
      expect(find.text('作品详情'), findsNothing);
      await t.tap(find.text(title));
      await t.pumpAndSettle();
      expect(find.text('作品详情'), findsOneWidget);
      expect(find.text(notes), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
    }
  });

  Future<void> refresh(WidgetTester t) async {
    await t.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
    await t.pumpAndSettle();
  }

  List<String> authors(WidgetTester t) => t
      .widgetList<Text>(find.textContaining(RegExp(r'^Author [A-D]$')))
      .map((text) => text.data!)
      .toList();

  testWidgets('opening finds new authors before the first manual refresh', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _BatchMock(const [
      ['Author A'],
      ['Author A', 'Author A'],
      ['Author B', 'Author C'],
      ['Author D'],
    ]);
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    expect(api.cursors, [null, 'second', 'third']);
    final batch = authors(t);
    expect(
      batch,
      unorderedEquals(['Author A', 'Author A', 'Author A', 'Author B', 'Author C']),
    );
    expect(batch.first, isNot('Author A'));
    expect(batch[1], isNot(batch.first));
    await t.tap(find.text('加载更多'));
    await t.pumpAndSettle();
    expect(api.cursors.last, 'fourth');
    expect(authors(t), [...batch, 'Author D']);
    expect(find.text('加载更多'), findsNothing);
  });

  testWidgets('opening retries a timed-out next page via load more', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _BatchMock()..timeoutOnce = true;
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    expect(api.cursors, [null, 'second']);
    expect(find.text('Demo-01'), findsOneWidget);
    await t.tap(find.text('加载更多'));
    await t.pumpAndSettle();
    expect(api.cursors, [null, 'second', 'second']);
    expect(find.text('Second author'), findsOneWidget);
  });

  testWidgets('opening stops at four pages and manual refresh continues', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _BatchMock(const [
      ['Author A'],
      ['Author A'],
      ['Author A'],
      ['Author A'],
      ['Author A'],
      ['Author B'],
    ]);
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    expect(api.cursors, [null, 'second', 'third', 'fourth']);
    expect(authors(t), List.filled(4, 'Author A'));
    await refresh(t);
    expect(api.cursors.skip(4), ['fifth', 'sixth']);
    expect(authors(t), ['Author B', 'Author A']);
  });

  testWidgets('reopening the workshop fetches a different lead', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _BatchMock(const [
      ['Author A', 'Author B', 'Author C', 'Author D'],
    ]);
    addTearDown(api.dispose);
    String? previous;
    for (var i = 0; i < 3; i++) {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
      await t.pumpAndSettle();
      expect(authors(t), unorderedEquals(api.pages.single));
      expect(authors(t).first, isNot(previous));
      previous = authors(t).first;
    }
    expect(api.cursors, [null, null, null]);
    expect(api.limits[1], isNot(api.limits.first));
    expect(api.limits.last, isNot(api.limits[1]));
  });

  testWidgets('public refresh changes the first author on a single page', (
    t,
  ) async {
    final api = _BatchMock(const [
      ['Author A', 'Author B'],
    ]);
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    final initial = authors(t);
    expect(initial, unorderedEquals(['Author A', 'Author B']));
    await refresh(t);
    expect(authors(t), initial.reversed.toList());
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    expect(authors(t), initial);
    await refresh(t);
    expect(authors(t), initial.reversed.toList());
    expect(api.cursors, [null, null, null, null]);
    expect(api.limits, everyElement(inInclusiveRange(20, 40)));
    for (var i = 1; i < api.limits.length; i++) {
      expect(api.limits[i], isNot(api.limits[i - 1]));
    }
  });

  testWidgets('public refresh cycles through multi-post author pages', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = _BatchMock(const [
      ['Author A', 'Author A'],
      ['Author B', 'Author B'],
    ]);
    addTearDown(api.dispose);
    await t.pumpWidget(MaterialApp(home: WorkshopPage(game: game, api: api)));
    await t.pumpAndSettle();
    expect(authors(t), ['Author B', 'Author A', 'Author B', 'Author A']);
    for (final author in ['Author A', 'Author B']) {
      await refresh(t);
      expect(authors(t), [author, author]);
    }
    expect(api.cursors, [null, 'second', null, 'second']);
  });

  testWidgets('public refresh rotates pages and changes the first work', (
    t,
  ) async {
    final api = _BatchMock();
    addTearDown(api.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: WorkshopPage(game: game, api: api),
      ),
    );
    await t.pumpAndSettle();
    expect(api.cursors, [null, 'second']);
    expect(find.text('Second author'), findsOneWidget);
    await refresh(t);
    expect(api.cursors.last, isNull);
    expect(find.text('Demo-01'), findsOneWidget);
  });

  test('HTTP negotiates mixed legacy and game ID results', () async {
    final api = HttpWorkshopApi.test((method, uri, headers, bytes, limit) async {
      expect(uri.queryParameters['limit'], '37');
      expect(headers['X-Workshop-Code-Types'], 'shareCode,gamertag');
      final work = {
        'game': 'fh6', 'kind': 'livery', 'ordinal': 247,
        'name': 'Test', 'description': '', 'images': [],
        'author': 'Author', 'state': 'approved', 'revision': 1,
        'publishedAt': '2025-01-01T00:00:00Z',
      };
      return (200, utf8.encode(jsonEncode({
        'items': [
          {...work, 'id': '1', 'code': '012345678'},
          {...work, 'id': '2', 'codeType': 'gamertag', 'code': 'Road Pilot#1'},
        ],
      })));
    });
    addTearDown(api.dispose);
    final page = await api.list(const WorkQuery(game, Kind.livery, limit: 37));
    expect(page.items.first.draft.codeType, CodeType.shareCode);
    expect(page.items.last.draft.code, 'Road Pilot#1');
  });

  test('game ID and old share code payloads stay distinct', () {
    expect(CodeType.gamertag.normalize('  Road Pilot#12 '), 'Road Pilot#12');
    expect(CodeType.gamertag.normalize('https://example.org'), isNull);
    expect(CodeType.gamertag.normalize('a' * 31), isNull);
    Draft sample(CodeType type) => Draft(
      game: game, kind: Kind.livery, ordinal: 247, name: 'Test',
      code: '012345678', codeType: type, authorized: true,
    );
    expect(sample(CodeType.shareCode).fields([]), isNot(contains('codeType')));
    expect(sample(CodeType.gamertag).fields([])['codeType'], 'gamertag');
  });

  test('PI boundaries match each game', () {
    expect(Rules.maxPi(HorizonGame.fh6, 'S1'), 800);
    expect(Rules.maxPi(HorizonGame.fh5, 'S1'), 900);
    expect(Rules.gradeForPi(HorizonGame.fh6, 799), 'S1');
    expect(Rules.gradeForPi(HorizonGame.fh5, 799), 'A');
    expect(Rules.gradeForPi(HorizonGame.fh6, 999), 'X');
  });
  test(
    'pending names stay private and approval updates both work types',
    () async {
      final api = WorkshopMock();
      addTearDown(api.dispose);
      await expectLater(
        api.requestDisplayName('NewDriver'),
        throwsA(WorkshopError.auth),
      );
      await api.send('13800000000');
      await api.login('13800000000', '123456');
      final request = await api.requestDisplayName(' NewDriver ');
      expect(request.nameRequest, (
        displayName: 'NewDriver',
        state: NameReview.pending,
      ));
      final tune = (await api.list(const WorkQuery(game, Kind.tune)))
          .items
          .single;
      expect(tune.displayAuthor, 'Demo-01');
      await expectLater(
        api.requestDisplayName('OtherDriver'),
        throwsA(WorkshopError.conflict),
      );
      api.reviewName(approved: false);
      expect((await api.detail(tune.id)).displayAuthor, 'Demo-01');
      await api.requestDisplayName('NewDriver');
      api.reviewName(approved: true);
      final updated = await api.detail(tune.id);
      final livery = (await api.list(const WorkQuery(game, Kind.livery)))
          .items
          .single;
      expect(updated.displayAuthor, 'NewDriver');
      expect(updated.author, tune.author);
      expect(updated.revision, tune.revision);
      expect(livery.authorProfile, updated.authorProfile);
      expect(livery.authorProfile!.badges, {
        AuthorBadge.officialCreator,
        AuthorBadge.tuner,
        AuthorBadge.liveryArtist,
      });
    },
  );

  test(
    'Workshop restores a saved refresh credential and deletes it on logout',
    () async {
      const channel = MethodChannel('test/workshop_session');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? stored = jsonEncode({
        'refresh': 'old',
        'requestId': 'resume-id',
        'author': 'Driver',
      });
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'read':
            return stored;
          case 'write':
            stored = call.arguments as String;
          case 'delete':
            stored = null;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final api = HttpWorkshopApi.test((
        method,
        uri,
        headers,
        bytes,
        limit,
      ) async {
        final path = uri.path.split('/').last;
        if (path == 'status') return (200, utf8.encode('{"available":true}'));
        final body = jsonDecode(utf8.decode(bytes!));
        if (path == 'logout') {
          expect(headers['Authorization'], 'Bearer restored-access');
          expect(body['refreshToken'], 'new-refresh');
          return (204, Uint8List(0));
        }
        expect(path, 'refresh');
        expect(body, {'refreshToken': 'old', 'requestId': 'resume-id'});
        final expiry = DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String();
        return (
          200,
          utf8.encode(
            jsonEncode({
              'accessToken': 'restored-access',
              'refreshToken': 'new-refresh',
              'expiresAt': expiry,
              'refreshExpiresAt': expiry,
              'author': 'Driver',
            }),
          ),
        );
      }, channel);
      addTearDown(api.dispose);
      expect(await api.available(), isTrue);
      expect(api.author, 'Driver');
      expect(jsonDecode(stored!)['refresh'], 'new-refresh');
      expect(stored, isNot(contains('restored-access')));
      await api.logout();
      expect(api.signedIn, isFalse);
      expect(stored, isNull);
    },
  );
  testWidgets(
    'login opens native consent once and exchanges only its token',
    (t) async {
      var issued = 0;
      const channel = MethodChannel('horizon_link/carrier');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'ready') return true;
        expect(call.method, 'authorize');
        expect(call.arguments['用户协议'], contains('工坊'));
        expect(call.arguments['隐私政策'], contains('阿里云'));
        issued++;
        return 'test-token';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      var enabled = false;
      final api = HttpWorkshopApi.test((
        method,
        uri,
        headers,
        bytes,
        limit,
      ) async {
        if (uri.path.endsWith('/status')) {
          return (
            200,
            utf8.encode(
              jsonEncode({'available': true, if (enabled) 'oneClick': true}),
            ),
          );
        }
        if (uri.path.endsWith('/me/profile')) return (404, Uint8List(0));
        expect(uri.path, '/api/horizon-link/workshop/auth/one-click');
        expect(method, 'POST');
        expect(headers.containsKey('Authorization'), isFalse);
        final body = jsonDecode(utf8.decode(bytes!));
        expect(body['accessToken'], 'test-token');
        expect(body['requestId'], isNotEmpty);
        final expiry = DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String();
        return (
          200,
          utf8.encode(
            jsonEncode({
              'accessToken': 'a',
              'refreshToken': 'b',
              'expiresAt': expiry,
              'refreshExpiresAt': expiry,
              'author': 'Driver',
            }),
          ),
        );
      });
      addTearDown(api.dispose);
      await api.available();
      expect(api.carrierEnabled, isFalse);
      await expectLater(
        api.loginWithCarrier('test-token'),
        throwsA(WorkshopError.unavailable),
      );
      enabled = true;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkshopProfile(api: api, game: game),
          ),
        ),
      );
      await t.tap(find.text('登录账号'));
      await t.pumpAndSettle();
      expect(issued, 1);
      expect(api.author, 'Driver');
    },
  );
  test(
    'HTTP shares one refresh, rotates both tokens and clears failed sessions',
    () async {
      var rotations = 0;
      var reject = false;
      final calls = <String>[];
      final api = HttpWorkshopApi.test((
        method,
        uri,
        headers,
        bytes,
        limit,
      ) async {
        final path = uri.path.split('/').last;
        calls.add(path);
        final body = bytes == null ? null : jsonDecode(utf8.decode(bytes));
        (int, Uint8List) response(int status, Object data) =>
            (status, utf8.encode(jsonEncode(data)));
        final expiry = DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String();
        if (path == 'sms') {
          return response(202, {
            'challengeId': 'test',
            'retryAfter': 60,
            'expiresAt': expiry,
          });
        }
        if (path == 'works') {
          if (reject || headers['Authorization'] == 'Bearer old') {
            return response(401, {});
          }
          expect(headers['Authorization'], 'Bearer new');
          return response(200, {'items': [], 'next': null});
        }
        if (path == 'refresh') {
          rotations++;
          expect(body['refreshToken'], reject ? 'second' : 'first');
          if (reject) return response(401, {});
        } else {
          expect(path, 'login');
        }
        return response(200, {
          'author': 'tester',
          'accessToken': rotations == 0 ? 'old' : 'new',
          'refreshToken': rotations == 0 ? 'first' : 'second',
          'expiresAt': expiry,
          'refreshExpiresAt': expiry,
        });
      });
      addTearDown(api.dispose);
      await api.send('13800000000');
      await expectLater(
        api.send('13800000000'),
        throwsA(isA<WorkshopThrottle>()),
      );
      expect(calls, ['sms']);
      await api.login('13800000000', '123456');
      await Future.wait([
        for (var i = 0; i < 3; i++) api.list(const WorkQuery.mine()),
      ]);
      expect(rotations, 1);
      reject = true;
      await expectLater(
        api.list(const WorkQuery.mine()),
        throwsA(WorkshopError.auth),
      );
      expect(rotations, 2);
      expect(api.author, isNull);
    },
  );
  test(
    'HTTP rejects untrusted upload origins and keeps bearer off WebP PUT',
    () async {
      var attempts = 0;
      final ids = <String>[];
      final api = HttpWorkshopApi.test((
        method,
        uri,
        headers,
        bytes,
        limit,
      ) async {
        final expiry = DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .toIso8601String();
        (int, Uint8List) response(int status, Object data) =>
            (status, utf8.encode(jsonEncode(data)));
        switch (uri.pathSegments.last) {
          case 'sms':
            return response(202, {'challengeId': 'test', 'retryAfter': 60});
          case 'login':
            return response(200, {
              'author': 'tester',
              'accessToken': 'a',
              'refreshToken': 'b',
              'expiresAt': expiry,
              'refreshExpiresAt': expiry,
            });
          case 'uploads':
            final host = attempts++ == 0
                ? 'example.test.evil.invalid'
                : 'example.test';
            return response(201, {
              'imageId': 'picture',
              'putUrls': {
                for (final size in PhotoSize.values)
                  size.name: 'https://$host/api/horizon-link/workshop/objects/picture?size=${size.name}',
              },
              'expiresAt': expiry,
            });
          case 'picture':
            expect(uri.host, 'example.test');
            expect(method, 'PUT');
            expect(headers, {'Content-Type': 'image/webp'});
            return (204, Uint8List(0));
          case 'works':
            final body = jsonDecode(utf8.decode(bytes!));
            ids.add(body['requestId']);
            expect(body['imageIds'], ['picture']);
            return response(412, {
              'error': {'code': 'STALE'},
            });
          default:
            throw StateError('unexpected route');
        }
      });
      addTearDown(api.dispose);
      await api.send('13800000000');
      await api.login('13800000000', '123456');
      final d = Draft(
        game: game,
        kind: Kind.livery,
        ordinal: 247,
        name: 'test',
        code: '012345678',
        authorized: true,
        images: [
          await prepareImage(base64Decode(_pixel)),
        ],
      );
      final request = Rules.requestId();
      await expectLater(api.save(d, request), throwsFormatException);
      for (var i = 0; i < 2; i++) {
        await expectLater(api.save(d, request), throwsA(WorkshopError.stale));
      }
      expect(ids, [request, request]);
      expect(attempts, 2);
    },
  );
  test('format, plain text and limits', () {
    expect(Rules.code(' 012-345 678 '), '012345678');
    for (final invalid in ['1234', '12345678x', '1234567890']) {
      expect(Rules.code(invalid), isNull);
    }
    expect(Rules.plain('车' * 300, 300), isTrue);
    for (final s in [
      '车' * 301,
      '<b>car</b>',
      'https://example.com',
      'example.cn/a',
      '[a](url)',
    ]) {
      expect(Rules.plain(s, 300), isFalse);
    }
  });
  test('image bytes are decoded, bounded and re-encoded', () async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.green, BlendMode.src);
    final im = await recorder.endRecording().toImage(2000, 100);
    final png = await im.toByteData(format: ui.ImageByteFormat.png);
    final processed = await prepareImage(
      Uint8List.fromList([...png!.buffer.asUint8List(), ...'Exif'.codeUnits]),
    );
    const channel = MethodChannel('horizon_link/documents');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'workshopImage');
      expect(call.arguments['maxBytes'], 5 * 1024 * 1024);
      return png.buffer.asUint8List();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final chosen = await pickPreview();
    final photo = await prepareImage(chosen!);
    final bytes = processed.variants![PhotoSize.hd]!;
    for (final size in PhotoSize.values) {
      final file = photo.variants![size]!;
      expect(file.length, lessThanOrEqualTo(size.limit));
      expect(String.fromCharCodes(file, 8, 12), 'WEBP');
    }
    Draft sample(int count) => Draft(
      game: game,
      kind: Kind.livery,
      ordinal: 247,
      name: '车',
      code: '123456789',
      authorized: true,
      images: List.filled(count, photo),
    );
    expect(sample(3).valid, isTrue);
    expect(sample(4).valid, isFalse);
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, Rules.edge);
    frame.image.dispose();
    codec.dispose();
    im.dispose();
    expect(String.fromCharCodes(bytes), isNot(contains('Exif')));
    for (final bad in [Uint8List(8), Uint8List(Rules.maxBytes + 1)]) {
      await expectLater(prepareImage(bad), throwsFormatException);
    }
  });
  test('guest, owner, idempotent revision, moderation, withdrawal', () async {
    final api = WorkshopMock();
    const q = WorkQuery(game, Kind.tune);
    final original = (await api.list(q)).items.first;
    final d = original.draft;
    expect(d.fields([]), containsPair('game', 'fh6'));
    expect(d.fields([]), containsPair('kind', 'tune'));
    expect(
      (await api.list(const WorkQuery(game, Kind.tune, ordinal: 249))).items,
      isEmpty,
    );
    expect(
      (await api.list(const WorkQuery(game, Kind.tune, search: '012-345-678')))
          .items
          .single
          .id,
      original.id,
    );
    await api.report(original.id, Reason.invalid, 'b' * 32);
    await expectLater(
      api.report(original.id, Reason.rights, 'b' * 32),
      throwsA(WorkshopError.conflict),
    );
    await expectLater(api.save(d, 'a' * 32), throwsA(isA<WorkshopError>()));
    await api.send('13800000000');
    await expectLater(
      api.login('13800000000', '000000'),
      throwsA(isA<WorkshopError>()),
    );
    await api.login('13800000000', '123456');
    await expectLater(api.save(d, 'c' * 32), throwsA(WorkshopError.conflict));
    final edit = await api.save(d, 'a' * 32, previous: original);
    expect(edit.state, Review.pending);
    expect(
      (await api.save(d, 'a' * 32, previous: original)).revision,
      edit.revision,
    );
    expect((await api.list(q)).items.where((w) => w.id == edit.id), isEmpty);
    await expectLater(api.detail(edit.id), throwsA(isA<WorkshopError>()));
    expect(
      (await api.list(const WorkQuery.mine())).items.first.state,
      Review.pending,
    );
    expect((await api.ownDetail(edit.id)).state, Review.pending);
    await api.withdraw(edit);
    final removed = (await api.list(const WorkQuery.mine())).items.first;
    expect(removed.state, Review.withdrawn);
    await api.delete(removed);
    await expectLater(api.ownDetail(edit.id), throwsA(WorkshopError.missing));
    await api.logout();
    await expectLater(api.ownDetail(edit.id), throwsA(WorkshopError.auth));
    await expectLater(
      api.list(const WorkQuery.mine()),
      throwsA(isA<WorkshopError>()),
    );
  });
  testWidgets('settings profile shares sign-in and sign-out with workshop', (
    t,
  ) async {
    final api = WorkshopMock();
    final active = ValueNotifier(true);
    addTearDown(active.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: active,
            builder: (_, value, child) => TickerMode(enabled: value, child: child!),
            child: WorkshopProfile(api: api, game: game),
          ),
        ),
      ),
    );
    await t.tap(find.text('登录账号'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '13800000000');
    await t.tap(find.text('获取验证码'));
    await t.pumpAndSettle();
    expect(find.text('请先阅读并同意用户协议和隐私政策'), findsOneWidget);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.text('获取验证码'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '123456');
    await t.tap(find.text('验证并继续'));
    await t.pumpAndSettle();
    expect(find.text('Demo-01'), findsOneWidget);
    await api.requestDisplayName('NewDriver');
    active.value = false;
    await t.pumpAndSettle();
    active.value = true;
    await t.pumpAndSettle();
    expect(find.text('Demo-01'), findsOneWidget);
    api.reviewName(approved: true);
    active.value = false;
    await t.pumpAndSettle();
    active.value = true;
    await t.pumpAndSettle();
    expect(find.text('NewDriver'), findsOneWidget);
    expect(find.text('Demo-01'), findsNothing);
    await t.tap(find.text('我的作品'));
    await t.pumpAndSettle();
    expect(find.text('山路抓地'), findsWidgets);
    await t.pageBack();
    await t.pumpAndSettle();
    await api.logout();
    await t.pumpAndSettle();
    expect(find.text('登录账号'), findsOneWidget);
  });
  testWidgets('vehicle filter shows three brands per row and combines search', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = WorkshopMock();
    await t.pumpWidget(
      MaterialApp(
        home: WorkshopPage(game: game, api: api),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('筛选车辆'));
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pumpAndSettle();
    // The first tap must already show the brand grid.
    final grid = t.widget<GridView>(find.byType(GridView));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      3,
    );
    await t.tap(
      find
          .descendant(of: find.byType(GridView), matching: find.byType(InkWell))
          .first,
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'no such model');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的车辆'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '');
    await t.pumpAndSettle();
    await t.tap(find.text('查看该品牌作品'));
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pumpAndSettle();
    expect(find.text('筛选车辆'), findsNothing);
    expect(find.text('没有符合条件的作品'), findsOneWidget);
  });
  testWidgets('performance filtering and distinct author and gamertag', (
    t,
  ) async {
    final api = WorkshopMock();
    await t.pumpWidget(
      MaterialApp(
        home: WorkshopPage(game: game, api: api),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切换至单列'));
    await t.pumpAndSettle();
    expect(find.text('Demo-01'), findsOneWidget);
    for (final badge in AuthorBadge.values) {
      expect(find.text(badge.label), findsOneWidget);
    }
    expect(find.text('作品推荐'), findsOneWidget);
    expect(find.text('900'), findsOneWidget);
    expect(find.text('S1'), findsOneWidget);
    expect(find.text('地平线玩家  DemoDriver'), findsOneWidget);
    await t.tap(find.text('山路抓地'));
    await t.pumpAndSettle();
    for (final badge in AuthorBadge.values) {
      expect(find.text(badge.label), findsOneWidget);
    }
    expect(find.text('作品推荐'), findsOneWidget);
    expect(find.text('地平线玩家  DemoDriver'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('filter-tune-type')));
    await t.pumpAndSettle();
    await t.tap(find.text('雨天').last);
    await t.pumpAndSettle();
    expect(find.text('山路抓地'), findsNothing);
    await t.tap(find.byKey(const ValueKey('filter-tune-type')));
    await t.pumpAndSettle();
    await t.tap(find.text('全部类型').last);
    await t.pumpAndSettle();
    expect(find.text('山路抓地'), findsOneWidget);
    await t.tap(find.text('筛选性能'));
    await t.pumpAndSettle();
    await t.tap(find.text('B').last);
    await t.pumpAndSettle();
    expect(find.text('没有符合条件的作品'), findsOneWidget);
    await t.tap(find.text('车辆涂装'));
    await t.pumpAndSettle();
    expect(find.text('海岸蓝'), findsOneWidget);
    expect(find.byKey(const ValueKey('filter-tune-type')), findsNothing);
    expect(find.byKey(const ValueKey('filter-performance')), findsNothing);
  });
  test('performance and gamertag contract', () {
    Draft draft(
      String? grade, {
      int? pi,
      String? tag,
      TuneType? type = TuneType.general,
      HorizonGame g = game,
    }) => Draft(
      game: g,
      kind: Kind.tune,
      ordinal: 247,
      name: '赛车',
      code: '123456789',
      authorized: true,
      tuneType: type,
      performance: grade,
      pi: pi,
      gamertag: tag,
    );
    expect(draft('R', type: null).valid, isFalse);
    for (final type in TuneType.values) {
      final tune = draft('R', type: type);
      expect(tune.valid, isTrue);
      expect(TuneType.parse(tune.fields([])['tuneType']), type);
    }
    expect(draft(null).valid, isFalse);
    expect(draft('R').valid, isTrue);
    expect(draft('R', g: HorizonGame.fh5).valid, isFalse);
    expect(draft('custom').valid, isFalse);
    expect(
      draft('custom', pi: 713, tag: 'Driver').fields([]),
      containsPair('gamertag', 'Driver'),
    );
    expect(draft('custom', pi: 713).valid, isTrue);
    expect(draft('A', tag: 'https://example.com').valid, isFalse);
  });
  testWidgets('data entry is closed by default', (t) async {
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DataPage(app: app, active: true)),
      ),
    );
    await t.tap(find.text('创意工坊'));
    await t.pumpAndSettle();
    expect(find.text('创意工坊暂未开放'), findsOneWidget);
    expect(find.text('投稿'), findsNothing);
  });
  testWidgets('FH5 dark English layout and filtered empty result', (t) async {
    await t.binding.setSurfaceSize(const Size(375, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        locale: const Locale('en'),
        localizationsDelegates: const [AppCopy.delegate],
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(375, 720),
            textScaler: TextScaler.linear(1.35),
            disableAnimations: true,
          ),
          child: WorkshopPage(game: HorizonGame.fh5, api: WorkshopMock()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Workshop'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'not_found');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(find.text('No matching works'), findsOneWidget);
  });
  testWidgets('guest copy, livery submission, edit and withdrawal on 320dp', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => t.binding.setSurfaceSize(null));
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      },
    );
    await t.pumpWidget(
      MaterialApp(
        home: WorkshopPage(game: game, api: WorkshopMock()),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切换至单列'));
    await t.pumpAndSettle();
    final copy = find.byTooltip('复制分享代码').first;
    await t.ensureVisible(copy);
    await t.pumpAndSettle();
    await t.tap(copy);
    await t.pump();
    expect(copied, matches(RegExp(r'^\d{9}$')));
    expect(find.text('作品详情'), findsNothing);
    final livery = find.text('车辆涂装').first;
    await t.ensureVisible(livery);
    await t.pumpAndSettle();
    await t.tap(livery);
    await t.pumpAndSettle();
    expect(find.text('海岸蓝'), findsOneWidget);
    await t.tap(find.text('投稿'));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      final target = find.text(label).last;
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      // CarCatalog caches futures created outside the widget test clock.
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
    }

    await t.enterText(find.byType(TextField).first, '13800000000');
    await t.ensureVisible(find.byType(Checkbox));
    await t.tap(find.byType(Checkbox));
    await tap('获取验证码');
    await t.enterText(find.byType(TextField).last, '123456');
    await tap('验证并继续');
    expect(find.text('性能指数 PI（选填）'), findsNothing);
    await tap('车辆调校');
    await tap('提交审核');
    expect(find.text('请选择性能等级'), findsOneWidget);
    await tap('请选择');
    await t.drag(find.byType(ListView).last, const Offset(0, -450));
    await t.pumpAndSettle();
    await tap('自定义');
    expect(find.text('自定义 PI'), findsOneWidget);
    await tap('车辆涂装');
    expect(find.text('自定义 PI'), findsNothing);
    await tap('提交审核');
    expect(find.text('请选择车辆'), findsOneWidget);
    await tap('选择车辆');
    await t.tap(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(ListTile),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('分享代码')), '012 000-009');
    await t.enterText(find.byKey(const ValueKey('作品名称')), '测试赛车');
    await t.enterText(find.byKey(const ValueKey('地平线玩家名称（选填）')), 'Road Pilot');
    await tap('我确认作品及图片为原创或已获授权');
    await tap('提交审核');
    expect(find.text('测试赛车'), findsNothing);
    await t.tap(find.byTooltip('我的作品'));
    await t.pumpAndSettle();
    expect(find.byTooltip('切换至单列'), findsNothing);
    expect(find.byTooltip('切换至双列'), findsNothing);
    expect(find.text('待审核'), findsOneWidget);
    await tap('测试赛车');
    expect(find.text('地平线玩家  Road Pilot'), findsOneWidget);
    await tap('修改作品');
    expect(find.text('Road Pilot'), findsOneWidget);
    await tap('游戏 ID');
    await t.enterText(find.byKey(const ValueKey('Xbox 游戏玩家代号')), ' A#1 ');
    await t.enterText(find.byKey(const ValueKey('作品名称')), '测试赛车二');
    await tap('我确认作品及图片为原创或已获授权');
    await tap('提交审核');
    await tap('测试赛车二');
    expect(find.text('A#1'), findsWidgets);
    expect(find.byTooltip('复制游戏 ID'), findsWidgets);
    await tap('撤回作品');
    await t.tap(find.widgetWithText(FilledButton, '撤回作品'));
    await t.pumpAndSettle();
    expect(find.text('已撤回'), findsOneWidget);
  });
}

const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const _longTitle = 'Tune 2 · Autumn mountain roads';
const _longAuthor = 'Mountain Road Workshop Author';

Finder _card(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(AppGroup));

Finder _cover(String title) =>
    find.descendant(of: _card(title), matching: find.byType(AspectRatio)).first;

class _AvailabilityMock extends _GalleryMock {
  bool open = false;
  int checks = 0;
  int details = 0;

  @override
  Future<bool> available() async {
    checks++;
    return open;
  }

  @override
  Future<Work> detail(String id) {
    details++;
    return super.detail(id);
  }
}

class _FavoritesMock extends _GalleryMock {
  bool offline = true;

  @override
  Future<Work> detail(String id) async {
    if (id == '2') throw WorkshopError.missing;
    if (id == '1' && offline) {
      offline = false;
      throw TimeoutException('offline');
    }
    return super.detail(id);
  }
}

class _GalleryMock extends WorkshopMock {
  _GalleryMock({this.photos = const {}});
  final Map<int, List<Preview>> photos;
  final requests = <(String, String?)>[];
  late final works = [
    for (var i = 1; i <= 4; i++)
      Work(
        '$i',
        Draft(
          game: HorizonGame.fh6,
          kind: Kind.tune,
          ordinal: i == 3 ? 999999 : 247,
          images: photos[i] ?? const [],
          name: i == 2 ? _longTitle : 'Tune $i',
          code: i == 2 ? 'Road Pilot#1' : '01234567$i',
          codeType: i == 2 ? CodeType.gamertag : CodeType.shareCode,
          description: 'Notes $i',
          authorized: true,
          tuneType: TuneType.circuit,
          performance: i == 2 ? Rules.custom : 'A',
          pi: i == 2 ? 795 : null,
        ),
        'Pilot $i',
        Review.approved,
        1,
        recommended: i == 2,
        authorProfile: i == 2
            ? (displayName: _longAuthor, badges: AuthorBadge.values.toSet())
            : null,
        publishedAt: DateTime.utc(2026, 12, 1),
      ),
  ];

  @override
  Future<WorkPage> list(WorkQuery query, {String? cursor}) async {
    requests.add((query.search, cursor));
    return cursor == null
        ? (
            items: works.take(3).toList(),
            next: query.search.isEmpty ? null : 'next',
          )
        : (items: [works.last], next: null);
  }

  @override
  Future<Work> detail(String id) async => works.singleWhere((w) => w.id == id);
}

class _BatchMock extends WorkshopMock {
  _BatchMock([
    this.pages = const [
      ['Demo-01'],
      ['Second author'],
    ],
  ]);

  final List<List<String>> pages;
  final cursors = <String?>[];
  final limits = <int>[];
  bool timeoutOnce = false;

  @override
  Future<WorkPage> list(WorkQuery query, {String? cursor}) async {
    const keys = [null, 'second', 'third', 'fourth', 'fifth', 'sixth'];
    final page = keys.indexOf(cursor);
    cursors.add(cursor);
    limits.add(query.limit);
    if (timeoutOnce && cursor != null) {
      timeoutOnce = false;
      throw TimeoutException('offline');
    }
    final w = (await super.list(query)).items.first;
    return (
      items: [
        for (final (index, author) in pages[page].indexed)
          Work(
            'work-$page-$index',
            w.draft,
            author,
            w.state,
            w.revision,
            publishedAt: w.publishedAt,
          ),
      ],
      next: page + 1 < pages.length ? keys[page + 1] : null,
    );
  }
}
