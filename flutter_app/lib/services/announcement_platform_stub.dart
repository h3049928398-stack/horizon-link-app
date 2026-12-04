import 'dart:typed_data';

class AnnouncementPlatform {
  Future<String?> read() async => null;
  Future<void> write(String value) async {}
  Future<Uint8List> fetch(Uri uri, int maxBytes) async =>
      throw UnsupportedError('Network unavailable');
  void close() {}
}
