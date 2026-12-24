// The decoded images of a document, for drawing.

import 'dart:async';
import 'dart:typed_data';

import 'package:wo_docx/wo_docx.dart';
import 'package:wx_dart/wx_dart.dart';

/// Decodes the images of a document when they are first drawn and keeps
/// them, the ones used last up to a limit.
///
/// ```dart
/// final WxBitmap? bitmap = pictures.bitmapOf(picture.part);   // null: not yet, or not at all
/// ```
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
    final Future<void> load = _load(part);
    _loading.add(load);
    unawaited(load.whenComplete(() => _loading.remove(load)));
    return null;
  }

  /// The image in [part] for [gc], see [bitmapOf].
  WxGraphicsBitmap? graphicsBitmapOf(String part, WxGraphicsContext gc) {
    final WxBitmap? bitmap = bitmapOf(part);
    return bitmap == null ? null : _drawn[part] ??= gc.createBitmap(bitmap);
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
        _bitmaps.remove(part);
        _drawn.remove(part);
      }
    }
  }
}

/// Decodes an image file of a document, not turned (see
/// [WoImageData.bytesToDecode]); null if it is of a format that the ports do
/// not know (EMF, WMF, TIFF) or damaged.
Future<WxBitmap?> woDecodeImage(Uint8List? bytes) async {
  final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
  return image == null ? null : wxLoadBitmapFromData(image.bytesToDecode);
}
