import 'dart:typed_data';

import 'car_thumbnail_disk_api.dart';

class CarThumbnailDiskCache implements CarThumbnailDiskStore {
  @override
  Future<Uint8List?> read(Uri uri) async => null;
  @override
  Future<void> write(
    Uri uri,
    Uint8List bytes, {
    bool Function()? canceled,
  }) async {}
  @override
  Future<void> remove(Uri uri) async {}
}
