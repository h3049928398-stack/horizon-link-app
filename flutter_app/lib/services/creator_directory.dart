import 'dart:convert';

import 'announcement_platform.dart';

typedef CreatorLink = ({String platform, Uri url});
typedef Creator = ({String gameId, List<CreatorLink> links});

class CreatorDirectory {
  static final endpoint = Uri.parse(
    'https://ninaaa.cloud/api/horizon-link/creators',
  );
  final _storage = AnnouncementPlatform.creators();
  static const maxBytes = 600 * 1024;

  Future<String?> read() => _storage.read();
  Future<void> write(String raw) => _storage.write(raw);
  Future<String> fetch() async =>
      utf8.decode(await _storage.fetch(endpoint, maxBytes));
  void close() => _storage.close();

  static List<Creator> parse(String raw) {
    final data = jsonDecode(raw);
    if (data is! Map ||
        data['version'] is! int ||
        data['version'] < 0 ||
        data['creators'] is! List ||
        data['creators'].length > 300) {
      throw const FormatException('Invalid creator directory');
    }
    String label(dynamic value, int max) {
      if (value is! String ||
          value.trim().isEmpty ||
          value.length > max ||
          RegExp(r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]')
              .hasMatch(value)) {
        throw const FormatException('Invalid label');
      }
      return value.trim();
    }

    CreatorLink link(dynamic item) {
      if (item is! Map) throw const FormatException('Invalid link');
      final value = label(item['url'], 2048);
      final url = Uri.tryParse(value);
      if (url == null ||
          url.scheme != 'https' ||
          !url.host.contains('.') ||
          url.userInfo.isNotEmpty ||
          RegExp(r'[\s\\]').hasMatch(value)) {
        throw const FormatException('Invalid profile URL');
      }
      return (platform: label(item['platform'], 24), url: url);
    }

    Creator creator(dynamic row) {
      if (row is! Map || row['links'] is! List || row['links'].length > 8) {
        throw const FormatException('Invalid creator');
      }
      return (
        gameId: label(row['gameId'], 64),
        links: (row['links'] as List).map(link).toList(),
      );
    }

    return (data['creators'] as List).map(creator).toList();
  }
}
