// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The decoded images of a document, for drawing.

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:wo_docx/wo_docx.dart';
import 'package:wx_dart/wx_dart.dart';

/// Decodes the images of a document when they are first drawn and keeps
/// them, the ones used last up to a limit.
///
/// ```dart
/// final WxBitmap? bitmap = pictures.bitmapOf(picture.part);   // null: not yet, or not at all
/// ```
///
/// SVG drawings are drawn for the size that they are shown in ([bitmapFor]).
class WoPictureCache {
  /// [onLoaded] is called when an image asked for has been decoded.
  WoPictureCache(this._document, this._onLoaded);

  final WoDocument _document;
  final void Function() _onLoaded;

  // Pixels kept in memory (4 bytes each); what is on the screen is kept
  // even if it is more.
  static const int _maxPixels = 60000000;

  // by part, the one used last at the end; null while it is being decoded
  // or if it cannot be
  final Map<String, WxBitmap?> _bitmaps = <String, WxBitmap?>{};
  final Map<String, WxGraphicsBitmap> _drawn = <String, WxGraphicsBitmap>{};
  final Set<String> _painted = <String>{};

  /// To be called before the view is painted.
  void beginPaint() => _painted.clear();

  // the images being decoded
  final Set<Future<void>> _loading = <Future<void>>{};

  /// Complete once all images asked for until now are decoded.
  Future<void> loaded() => Future.wait(_loading);

  /// The image in [part], null if it is not decoded yet or cannot be.
  WxBitmap? bitmapOf(String part) {
    _painted.add(part);
    if (_bitmaps.containsKey(part)) {
      final WxBitmap? bitmap = _bitmaps.remove(part);
      _bitmaps[part] = bitmap;
      return bitmap;
    }
    _bitmaps[part] = null;
    _keepLoading(_load(part));
    return null;
  }

  // The SVG drawings by part, null for those that are not drawn as such.
  final Map<String, WoSvgImage?> _svgs = <String, WoSvgImage?>{};
  // the key in [_bitmaps] last drawn of each
  final Map<String, String> _svgShown = <String, String>{};

  /// The image of [picture] to be shown in [size] pixels: its SVG drawing, if
  /// it has one that looks alike in all ports, made for this size, else as
  /// [bitmapOf]. While it is made for another size than before, the one from
  /// before.
  WxBitmap? bitmapFor(WoPicture picture, WxSize size) => _bitmaps[_keyFor(picture, size)];

  /// The image of [picture] for [gc], see [bitmapFor].
  WxGraphicsBitmap? graphicsBitmapFor(WoPicture picture, WxSize size, WxGraphicsContext gc) {
    final String key = _keyFor(picture, size);
    final WxBitmap? bitmap = _bitmaps[key];
    return bitmap == null ? null : _drawn[key] ??= gc.createBitmap(bitmap);
  }

  // The key in [_bitmaps] of what is to be drawn for [picture], which is asked for.
  String _keyFor(WoPicture picture, WxSize size) {
    final String? part = picture.svgPart;
    final WoSvgImage? svg =
        part == null ? null : _svgs.putIfAbsent(part, () => woSvgOf(picture, _document.package));
    if (svg == null) {
      bitmapOf(picture.part);
      return picture.part;
    }
    final WxSize pixels = woSvgPixels(size.x.toDouble(), size.y.toDouble());
    final String key = '$part ${pixels.x}x${pixels.y}';
    if (_bitmaps.containsKey(key)) {
      _bitmaps[key] = _bitmaps.remove(key); // the one used last
    } else {
      _bitmaps[key] = null;
      _keepLoading(_loadSvg(picture, svg, key, pixels));
    }
    if (_bitmaps[key] != null) _svgShown[part!] = key;
    final String shown = _svgShown[part] ?? key;
    _painted
      ..add(key)
      ..add(shown);
    return shown;
  }

  Future<void> _loadSvg(WoPicture picture, WoSvgImage svg, String key, WxSize size) async {
    final WxBitmap? bitmap = await woDrawSvg(svg, size);
    if (bitmap == null) {
      // the image beside it
      _bitmaps.remove(key);
      _svgs[picture.svgPart!] = null;
      if (picture.part != picture.svgPart) await _load(picture.part);
      return;
    }
    // other sizes that are not on the screen are not needed any more
    for (final String other in _bitmaps.keys.toList()) {
      if (other.startsWith('${picture.svgPart} ') && _bitmaps[other] != null && !_painted.contains(other)) _drop(other);
    }
    _bitmaps[key] = bitmap;
    _dropOld();
    _onLoaded();
  }

  void _drop(String key) {
    final WxBitmap? bitmap = _bitmaps.remove(key);
    _drawn.remove(key);
    _svgShown.removeWhere((String part, String shown) => shown == key);
    if (key.contains(' ')) bitmap?.dispose(); // (nobody else has a drawing)
  }

  void _keepLoading(Future<void> load) {
    _loading.add(load);
    unawaited(load.whenComplete(() => _loading.remove(load)));
  }

  Future<void> _load(String part) async {
    final WxBitmap? bitmap = await woDecodeImage(_document.package.bytesOf(part));
    if (bitmap == null) return; // stays a placeholder
    _bitmaps[part] = bitmap;
    _dropOld();
    _onLoaded();
  }

  void _dropOld() {
    int pixels = 0;
    for (final String part in _bitmaps.keys.toList().reversed) {
      final WxBitmap? bitmap = _bitmaps[part];
      if (bitmap == null) continue;
      pixels += bitmap.getWidth() * bitmap.getHeight();
      if (pixels > _maxPixels && !_painted.contains(part)) {
        _drop(part);
      }
    }
  }
}

/// The SVG drawing of [picture] if it is to be drawn: always without an image
/// beside it, else only if it looks alike in all ports (`WoSvgImage.isPortable`).
WoSvgImage? woSvgOf(WoPicture picture, WoDocxPackage package) {
  final String? part = picture.svgPart;
  final Uint8List? bytes = part == null ? null : package.bytesOf(part);
  final WoSvgImage? svg = bytes == null ? null : WoSvgImage.read(bytes);
  return svg != null && (svg.isPortable || part == picture.part) ? svg : null;
}

/// The size in which an SVG drawing is made to be shown in [width] x [height]
/// pixels: the same, but smaller if that is very large.
WxSize woSvgPixels(double width, double height) {
  const double most = 16000000;
  final double scale = width * height > most ? sqrt(most / (width * height)) : 1;
  return WxSize((width * scale).ceil().clamp(1, 16000), (height * scale).ceil().clamp(1, 16000));
}

/// Draws [svg] as a bitmap of [size] pixels with a transparent background; null
/// if that fails.
Future<WxBitmap?> woDrawSvg(WoSvgImage svg, WxSize size) async {
  final WxBitmapBundle bundle = WxBitmapBundle.fromSVG(svg.markup(size.x, size.y), size);
  final WxBitmap drawing = bundle.getBitmap(wxDefaultSize);
  if (!await drawing.waitUntilOk(maxMillis: 10000)) return null;
  if (!wxIsWeb()) return drawing;
  // in a browser this is the drawing itself, drawn anew each time: its pixels
  final WxBitmap bitmap = bundle.getBitmap(size);
  final bool isOk = await bitmap.waitUntilOk();
  drawing.dispose();
  return isOk ? bitmap : null;
}

/// Reads a file with a picture to be inserted, an image or an SVG drawing; null if
/// [bytes] are neither or cannot be drawn. An image is made of a drawing, for
/// programs that show no SVG and where the ports differ.
Future<WoImageData?> woReadPicture(Uint8List bytes) async {
  final WoImageData? image = WoImageData.read(bytes);
  if (image != null) return image;
  final WoSvgImage? svg = WoSvgImage.read(bytes);
  if (svg == null) return null;
  // sharp when printed, but not huge
  final double scale = min(4, 2000 / max(svg.width, svg.height));
  final WxSize size = WxSize(max(1, (svg.width * scale).round()), max(1, (svg.height * scale).round()));
  final WxBitmap? bitmap = await woDrawSvg(svg, size);
  final WxImage? pixels = await bitmap?.convertToImage();
  bitmap?.dispose();
  return pixels == null
      ? null
      : WoImageData.fromPixels(pixels.getWidth(), pixels.getHeight(), pixels.getRGBA()).withSvg(svg);
}

/// Decodes an image file of a document, not turned (see
/// [WoImageData.bytesToDecode]); null if it is of a format that the ports do
/// not know (EMF, WMF, TIFF) or damaged.
Future<WxBitmap?> woDecodeImage(Uint8List? bytes) async {
  final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
  return image == null ? null : wxLoadBitmapFromData(image.bytesToDecode);
}
