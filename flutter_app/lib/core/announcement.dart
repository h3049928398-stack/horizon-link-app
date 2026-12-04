import 'dart:convert';

const announcementMaxBytes = 128 * 1024;
const announcementImageMaxBytes = 4 * 1024 * 1024;

bool publicContentUri(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty &&
    uri.query.isEmpty &&
    uri.fragment.isEmpty &&
    uri.port == 443;

class AnnouncementBlock {
  final String type, text, english;
  final Uri? image;
  const AnnouncementBlock(this.type, this.text, this.english, this.image);
  String label(bool en) => en && english.isNotEmpty ? english : text;
  Map<String, dynamic> toJson() => {
    'type': type,
    if (image != null) 'url': image.toString(),
    'text': text,
    'english': english,
  };
}

/// One shared announcement for both games. Revisions increase globally.
class Announcement {
  final int revision;
  final bool enabled;
  final String title, titleEn;
  final List<AnnouncementBlock> blocks;
  const Announcement(
    this.revision,
    this.enabled,
    this.title,
    this.titleEn,
    this.blocks,
  );
  String heading(bool en) => en && titleEn.isNotEmpty ? titleEn : title;
  String get identity => jsonEncode({
    'revision': revision,
    'enabled': enabled,
    'title': title,
    'titleEn': titleEn,
    'blocks': blocks.map((b) => b.toJson()).toList(),
  });

  static Announcement parse(String raw, Uri source) {
    if (utf8.encode(raw).length > announcementMaxBytes ||
        !publicContentUri(source)) {
      throw const FormatException('Invalid announcement size or source');
    }
    final value = jsonDecode(raw);
    if (value is! Map<String, dynamic> ||
        value['schema'] != 1 ||
        value['revision'] is! int ||
        value['revision'] < 1 ||
        value['enabled'] is! bool ||
        value['blocks'] is! List ||
        (value['blocks'] as List).length > 24) {
      throw const FormatException('Invalid announcement schema');
    }
    String text(
      Map<String, dynamic> map,
      String key,
      int max, {
      bool required = false,
    }) {
      final v = map[key] ?? '';
      if (v is! String || v.length > max || (required && v.trim().isEmpty)) {
        throw FormatException('Invalid announcement $key');
      }
      return v;
    }

    final enabled = value['enabled'] as bool;
    final title = text(value, 'title', 160, required: enabled);
    final titleEn = text(value, 'titleEn', 240);
    final blocks = <AnnouncementBlock>[];
    var imageCount = 0;
    for (final block in value['blocks']) {
      if (block is! Map<String, dynamic>) {
        throw const FormatException('Invalid block');
      }
      final type = block['type'];
      if (type != 'text' && type != 'image') {
        throw const FormatException('Unsupported block');
      }
      Uri? image;
      if (type == 'image') {
        if (++imageCount > 6) throw const FormatException('Too many images');
        image = Uri.tryParse(text(block, 'url', 2048, required: true));
        if (image == null ||
            !publicContentUri(image) ||
            image.origin != source.origin) {
          throw const FormatException(
            'Images must use the announcement HTTPS origin',
          );
        }
      }
      blocks.add(
        AnnouncementBlock(
          type,
          text(block, 'text', 12000, required: true),
          text(block, 'english', 16000),
          image,
        ),
      );
    }
    if (enabled && blocks.isEmpty) {
      throw const FormatException('Empty announcement');
    }
    return Announcement(
      value['revision'],
      enabled,
      title,
      titleEn,
      List.unmodifiable(blocks),
    );
  }
}
