import '../core/horizon_game.dart';

Future<String?> readWeeklyCache([HorizonGame game = HorizonGame.fh6]) async =>
    null;
void cancelWeeklyRequests() {}
Future<void> writeWeeklyCache(
  String value, [
  HorizonGame game = HorizonGame.fh6,
]) async {}
Future<String> fetchWeekly(Uri uri) async =>
    throw UnsupportedError('HTTP unavailable');
