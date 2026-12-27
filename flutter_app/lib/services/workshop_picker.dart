import 'package:flutter/services.dart';

Future<Uint8List?> pickBytes(int limit) =>
    const MethodChannel('horizon_link/documents')
        .invokeMethod<Uint8List>('workshopImage', {'maxBytes': limit});
