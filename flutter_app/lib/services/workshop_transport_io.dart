import 'dart:io';
import 'dart:typed_data';

Future<(int, Uint8List)> transfer(
  String method,
  Uri uri,
  Map<String, String> headers,
  Uint8List? bytes,
  int limit,
) async {
  final client = HttpClient();
  Future<(int, Uint8List)> run() async {
    final request = await client.openUrl(method, uri);
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    if (bytes != null) {
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close();
    final data = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (data.length + chunk.length > limit) throw const FormatException();
      data.add(chunk);
    }
    return (response.statusCode, data.takeBytes());
  }

  try {
    return await run().timeout(
      Duration(seconds: method == 'PUT' ? 45 : 12),
    );
  } finally {
    client.close(force: true);
  }
}
