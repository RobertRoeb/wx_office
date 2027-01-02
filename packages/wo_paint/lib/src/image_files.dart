// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Images of other programs: files of all formats, and the clipboard.

import 'dart:typed_data';

import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// Reads an image file: PNG exactly, other formats (JPEG, GIF, BMP) as the
/// platform reads them. Throws a [WoImageException] if it cannot be read.
Future<WoImage> woReadImage(Uint8List bytes) async {
  if (bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50) return WoImage.readPng(bytes);
  return await _read(await wxLoadBitmapFromData(bytes)) ?? (throw WoImageException('not an image that can be read'));
}

Future<WoImage?> _read(WxBitmap? bitmap) async {
  if (bitmap == null || !await bitmap.waitUntilOk()) return null;
  final WxImage? pixels = await bitmap.convertToImage();
  return pixels == null ? null : WoImage.fromRgba(pixels.getWidth(), pixels.getHeight(), pixels.getRGBA());
}

/// The data for the clipboard: [image] as a bitmap, and where bitmaps lose
/// the transparency also as a PNG file. [bitmap] is the same image, ready.
WxDataObject woImageDataObject(WoImage image, WxBitmap bitmap) {
  final WxDataObjectComposite data = WxDataObjectComposite();
  final WxDataFormat? png = woPngFormat;
  if (png != null) data.add(WxCustomDataObject(png)..setCustomData(image.writePng()), preferred: true);
  data.add(WxBitmapDataObject(bitmap));
  return data;
}

/// The image on the open [clipboard], null if there is none. The clipboard is
/// read at once, before the first await (see [WxClipboard]).
Future<WoImage?> woClipboardImage(WxClipboard clipboard) async {
  final WxDataObjectComposite data = WxDataObjectComposite();
  final List<WxCustomDataObject> files = <WxCustomDataObject>[
    for (final WxDataFormat format in woImageFormats) WxCustomDataObject(format),
  ];
  files.forEach(data.add);
  final WxBitmapDataObject bitmap = WxBitmapDataObject(WxBitmap(1, 1));
  data.add(bitmap);
  if (!await clipboard.getDataAsync(data)) return null;
  final WxDataFormat received = data.getReceivedFormat();
  for (int i = 0; i < files.length; i++) {
    if (woIsSameFormat(woImageFormats[i], received)) return woReadImage(files[i].getCustomData());
  }
  // in browsers the PNG file itself
  final Uint8List? bytes = wxUsesNative() ? null : bitmap.getData(WxDataFormat(wxDF_BITMAP));
  if (bytes != null && bytes.isNotEmpty) return woReadImage(bytes);
  return _read(bitmap.getBitmap());
}
