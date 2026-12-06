import 'dart:typed_data';

abstract interface class CarThumbnailDiskStore {
  Future<Uint8List?> read(Uri uri);
  Future<void> remove(Uri uri);
  Future<void> write(Uri uri, Uint8List bytes, {bool Function()? canceled});
}
