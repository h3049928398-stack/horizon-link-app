import 'dart:typed_data';

Future<(int, Uint8List)> transfer(
  String method,
  Uri uri,
  Map<String, String> headers,
  Uint8List? bytes,
  int limit,
) => throw UnsupportedError('Workshop HTTP requires native IO');
