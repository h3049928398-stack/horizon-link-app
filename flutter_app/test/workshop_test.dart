import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/workshop.dart';
import 'package:horizon_link/pages/data_page.dart';
import 'package:horizon_link/pages/workshop_page.dart';
import 'package:horizon_link/services/workshop.dart';
import 'package:horizon_link/services/workshop_image.dart';

import 'package:horizon_link/widgets/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Future.wait(HorizonGame.values.map(CarCatalog.load));
  });
  const game = HorizonGame.fh6;
  testWidgets('public refresh rotates pages and changes the first work', (
    t,
  ) async {
    final api = _BatchMock();
    await t.pumpWidget(
      MaterialApp(
        home: WorkshopPage(game: game, api: api),
      ),
    );
    await t.pumpAndSettle();
    Future<void> refresh() async {
      await t
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await t.pumpAndSettle();
    }

    await refresh();
    expect(api.cursors, [null, 'second']);
    expect(find.text('Second author'), findsOneWidget);
    await refresh();
    expect(api.cursors.last, isNull);
    expect(find.text('Demo-01'), findsOneWidget);
  });
  test('HTTP negotiates mixed legacy and game ID results', () async {
    final api = HttpWorkshopApi.test((method, uri, headers, bytes, limit) async {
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
    final page = await api.list(const WorkQuery(game, Kind.livery));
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
          await prepareImage(base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          )),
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
    final copy = find.byTooltip('复制分享代码').first;
    await t.ensureVisible(copy);
    await t.pumpAndSettle();
    await t.tap(copy);
    await t.pump();
    expect(copied, matches(RegExp(r'^\d{9}$')));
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

class _BatchMock extends WorkshopMock {
  final cursors = <String?>[];
  @override
  Future<WorkPage> list(WorkQuery query, {String? cursor}) async {
    cursors.add(cursor);
    final w = (await super.list(query)).items.first;
    final other = Work(
      'other',
      w.draft,
      'Second author',
      w.state,
      w.revision,
      publishedAt: w.publishedAt,
    );
    return (
      items: cursor == null ? [w] : [other],
      next: cursor == null ? 'second' : null,
    );
  }
}
