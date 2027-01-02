// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Writes a bitmap as a PNG file.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:wx_dart/wx_dart.dart';

/// [bitmap] as a PNG file without transparency; null if its pixels cannot be
/// read. (package:image, which the paint program uses, would be loaded with the
/// writer in a browser for this alone.)
Future<Uint8List?> woPngOf(WxBitmap bitmap) async {
  final WxImage? image = await bitmap.convertToImage();
  if (image == null) return null;
  final int width = image.getWidth();
  final int height = image.getHeight();
  final Uint8List rgba = image.getRGBA();
  // every row begins with its filter: none
  final Uint8List rows = Uint8List((width * 3 + 1) * height);
  int to = 0;
  for (int y = 0; y < height; y++) {
    to++;
    for (int from = y * width * 4; from < (y + 1) * width * 4; from += 4) {
      rows[to++] = rgba[from];
      rows[to++] = rgba[from + 1];
      rows[to++] = rgba[from + 2];
    }
  }
  final BytesBuilder png = BytesBuilder()..add(const <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  void chunk(String type, List<int> data) {
    final Uint8List body = Uint8List.fromList(<int>[...type.codeUnits, ...data]);
    png
      ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
      ..add(body)
      ..add((ByteData(4)..setUint32(0, getCrc32(body))).buffer.asUint8List());
  }

  final ByteData header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bits
    ..setUint8(9, 2); // red, green, blue
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', const ZLibEncoder().encodeBytes(rows));
  chunk('IEND', const <int>[]);
  return png.takeBytes();
}
