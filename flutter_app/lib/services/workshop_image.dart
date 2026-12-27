import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

import '../core/workshop.dart';
import 'workshop_picker.dart'
    if (dart.library.js_interop) 'workshop_picker_web.dart';

Future<Uint8List?> pickPreview() => pickBytes(Rules.maxBytes);

typedef _Pixels = ({Uint8List rgba, int width, int height, int edge, int limit});

// Only decoded pixels cross into the encoder. No container metadata survives.
Uint8List _encode(_Pixels pixels) {
  var image = img.Image.fromBytes(
    width: pixels.width,
    height: pixels.height,
    bytes: pixels.rgba.buffer,
    bytesOffset: pixels.rgba.offsetInBytes,
    numChannels: 4,
  );
  final longest = math.max(image.width, image.height);
  if (longest > pixels.edge) {
    final scale = pixels.edge / longest;
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  }
  var quality = 88;
  for (var attempt = 0; attempt < 7; attempt++) {
    final file = img.WebPEncoder(
      lossless: false,
      quality: quality,
      method: 2,
      alphaQuality: 75,
    ).encode(image);
    if (file.length <= pixels.limit) return file;
    final ratio = pixels.limit / file.length;
    if (quality > 54) {
      quality = (quality * math.sqrt(ratio)).round().clamp(
        54,
        quality - 6 < 54 ? 54 : quality - 6,
      );
    } else {
      final scale = math.sqrt(ratio) * .92;
      image = img.copyResize(
        image,
        width: math.max(1, (image.width * scale).round()),
        height: math.max(1, (image.height * scale).round()),
        interpolation: img.Interpolation.average,
      );
    }
  }
  throw const FormatException();
}

bool _processing = false;
Future<Preview> prepareImage(
  Uint8List bytes, {
  void Function(int)? progress,
  bool Function()? cancelled,
}) async {
  if (_processing) throw StateError('Image processing in progress');
  _processing = true;
  try {
    return await _prepare(bytes, progress, () => cancelled?.call() ?? false);
  } finally {
    _processing = false;
  }
}

Future<Preview> _prepare(
  Uint8List bytes,
  void Function(int)? progress,
  bool Function() cancelled,
) async {
  bool signature(int offset, List<int> head) {
    if (bytes.length < offset + head.length) return false;
    for (var i = 0; i < head.length; i++) {
      if (bytes[offset + i] != head[i]) return false;
    }
    return true;
  }

  if (bytes.length > Rules.maxBytes ||
      !(signature(0, [255, 216, 255]) ||
          signature(0, [137, 80, 78, 71, 13, 10, 26, 10]) ||
          signature(0, 'RIFF'.codeUnits) && signature(8, 'WEBP'.codeUnits) ||
          signature(4, 'ftyp'.codeUnits) &&
              bytes.length >= 12 &&
              const {
                'heic',
                'heix',
                'mif1',
                'hevc',
                'hevx',
              }.contains(String.fromCharCodes(bytes, 8, 12)))) {
    throw const FormatException();
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      if (w * h > 40000000) throw const FormatException();
      if (w <= Rules.edge && h <= Rules.edge) {
        return const ui.TargetImageSize();
      }
      return w >= h
          ? const ui.TargetImageSize(width: Rules.edge, height: null)
          : const ui.TargetImageSize(width: null, height: Rules.edge);
    },
  );
  try {
    if (codec.frameCount != 1) throw const FormatException();
    final image = (await codec.getNextFrame()).image;
    final width = image.width;
    final height = image.height;
    final ByteData? raw;
    try {
      raw = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    } finally {
      image.dispose();
    }
    if (raw == null) throw const FormatException();
    final files = <PhotoSize, Uint8List>{};
    for (final size in PhotoSize.values) {
      if (cancelled()) throw const FormatException();
      files[size] = await compute(_encode, (
        rgba: Uint8List.sublistView(raw),
        width: width,
        height: height,
        edge: size.edge,
        limit: size.limit,
      ));
      if (cancelled()) throw const FormatException();
      progress?.call(files.length);
    }
    return Preview.local(files);
  } finally {
    codec.dispose();
  }
}
