import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<Uint8List?> pickBytes(int limit) async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/png,image/webp';
  final done = Completer<void>();
  void finish(web.Event event) {
    if (!done.isCompleted) done.complete();
  }

  input.addEventListener('cancel', finish.toJS);
  input.addEventListener('change', finish.toJS);
  input.click();
  await done.future;
  final file = input.files?.item(0);
  if (file == null) return null;
  if (file.size > limit) throw const FormatException();
  return (await file.arrayBuffer().toDart).toDart.asUint8List();
}
