import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/navigation.dart';
import 'package:horizon_link/core/road_graph.dart';
import 'package:horizon_link/pages/map_page.dart';
import 'package:horizon_link/core/horizon_game.dart';

class ConnectionController extends AppController {
  ConnectionController() : super(persist: false, tick: false);
  bool online = false;
  @override
  bool get connected => online;
}

const target = MapPlace('goal', 'Target', '房屋', MapPoint(100, 0, 0));
RoadGraph graph() => RoadGraph(
  const [MapPoint(0, 0, 0), MapPoint(200, 0, 0)],
  const [RoadSegment(0, 0, 0, 1, 200, '')],
  [[]],
  places: [target],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'connected map preparation, missing location and success are distinct',
    () {
      final app = ConnectionController()..online = true;
      addTearDown(app.dispose);
      expect(app.navigateTo(target), '地图正在准备，请稍后重试');
      app.navigation = NavigationState(graph());
      expect(app.navigateTo(target), '等待车辆定位，请进入游戏驾驶');
      app.navigation!.update(const MapPoint(10, 0, 0));
      expect(app.navigateTo(target), isNull);
      expect(app.navigation!.route, isNotNull);
      final route = app.navigation!.route;
      app.online = false;
      expect(app.navigateTo(target), '未连接游戏');
      expect(app.navigation!.route, same(route));
    },
  );
  for (final game in HorizonGame.values) {
    test('disconnected navigation blocks selected game $game', () {
      final app = ConnectionController()..settings.game = game;
      addTearDown(app.dispose);
      expect(app.navigateTo(target), '未连接游戏');
    });
  }
  for (final stale in [false, true]) {
    test('disconnected navigation refuses even with stale location $stale', () {
      final app = ConnectionController();
      addTearDown(app.dispose);
      if (stale) {
        app.navigation = NavigationState(graph())
          ..update(const MapPoint(10, 0, 0));
      }
      app.navigateTo(target);
      expect(app.message, '未连接游戏');
      expect(app.destination, isNull);
      expect(app.navigation?.route, isNull);
    });
  }
  testWidgets(
    'map navigation shows a dismissible disconnected dialog and keeps selection',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = ConnectionController()..roadGraph = graph();
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MapPage(app: app)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Target');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Target').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('导航到这里'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('未连接游戏'), findsOneWidget);
      expect(find.textContaining('游戏连接'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(find.text('导航到这里'), findsOneWidget);
      expect(app.navigation?.route, isNull);
      await tester.pump(const Duration(seconds: 4));
    },
  );
}
