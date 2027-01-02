// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Draws a drawing with a graphics context of wxDart.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'draw_state.dart';

/// Draws the items of a [WoDrawing] and measures its texts, with the fonts and pictures
/// it needs.
///
/// What wxDart has no means for looks different: a clip path is the rectangle around it,
/// a line with a gradient has the colour in its middle, the outline of a text is missing.
///
/// ```dart
/// final WxDrawingPainter painter = WxDrawingPainter(view, onLoaded: view.refresh);
/// drawing.measureText = painter.measure;
/// painter.paint(gc, drawing.items, WoDrawingMatrix.scaling(2, 2));
/// ```
class WxDrawingPainter extends WxPathPainter {
  /// Creates the painter for [window]. [onLoaded] is called when a font or a picture has arrived:
  /// measures are different then. [isExact] is for a context that takes coordinates as they are, like
  /// that of a PDF.
  WxDrawingPainter(this.window, {required this.onLoaded, super.isExact});

  final WxWindow window;
  final void Function() onLoaded;

  bool _isGone = false;

  /// To be called when the window goes: fonts and pictures may still be on their way.
  void dispose() {
    _isGone = true;
    _endMeasuring();
  }

  /// As in [WxPathPainter]; [isBitmap]: [gc] draws into a bitmap.
  @override
  void paint(WxGraphicsContext gc, List<WoDrawingItem> items, WoDrawingMatrix view,
      {WoDrawingRect? visible, WoDrawingMatrix? Function(WoDrawingItem item)? moved, bool isBitmap = false, double opacity = 1}) {
    _isBitmap = isBitmap;
    super.paint(gc, items, view, visible: visible, moved: moved, opacity: opacity);
  }

  // ---- Text ----

  // Texts are drawn in this size and scaled, so that their width does not depend on the zoom.
  static const double _fontPixels = 100;

  final Map<(String, bool, bool), (WxFont, double)> _fonts = <(String, bool, bool), (WxFont, double)>{};
  double _fontScale = 0;
  late final WxInfoDC _dc = WxInfoDC(window);

  static const Map<String, String> _generic = <String, String>{
    'sans-serif': 'Arial', 'serif': 'Times New Roman', 'monospace': 'Courier New', 'system-ui': 'Arial', //
  };

  /// The bundled font file (see [WxBundledResources]) for texts of [style]; null if another font is
  /// taken.
  static String? fontFileOf(WoDrawingStyle style) => WxBundledResources.fontFile(_familyOf(style),
      bold: style.isBold, italic: style.isItalic);

  // The fonts that come with the program where there is one for it: they look the same everywhere.
  static String _familyOf(WoDrawingStyle style) {
    final String wanted = _nameOf(style);
    return woFontMetrics(wanted)?.family ?? wanted;
  }

  static String _nameOf(WoDrawingStyle style) {
    final String named = woFontFamilies(style.fontFamily).firstOrNull ?? 'serif';
    return _generic[named.toLowerCase()] ?? named;
  }

  // The font of [style] and its ascent, for [_fontPixels].
  (WxFont, double) _fontOf(WoDrawingStyle style) {
    // Native on Linux and Windows: points are not pixels, see WxDocumentView
    double size = _fontPixels, scale = 1;
    if (wxUsesNative() && (wxIsLinux() || wxIsMSW())) {
      if (wxIsMSW()) scale = window.getDPIScaleFactor();
      size *= 72 / (96 * scale);
    }
    if (scale != _fontScale) {
      _fonts.clear();
      _fontScale = scale;
    }
    final String wanted = _nameOf(style);
    final (String, bool, bool) key = (wanted, style.isBold, style.isItalic);
    final (WxFont, double)? known = _fonts[key];
    if (known != null) return known;
    final String family = _familyOf(style);
    final String? file = fontFileOf(style);
    if (file != null && !WxBundledResources.isFontLoaded(file)) {
      _load(WxBundledResources.loadFont(file).then((bool ok) {
        if (!ok || _isGone) return;
        _fonts.clear();
        onLoaded();
      }));
    }
    final String lower = family.toLowerCase();
    final WxFont font = WxFont(size,
        family: lower.contains('mono') || lower.contains('courier')
            ? wxFONTFAMILY_TELETYPE
            : lower.contains('serif') && !lower.contains('sans') || lower.contains('times') || lower == 'caladea'
                ? wxFONTFAMILY_ROMAN
                : wxFONTFAMILY_SWISS,
        style: style.isItalic ? wxFONTSTYLE_ITALIC : wxFONTSTYLE_NORMAL,
        weight: style.isBold ? wxFONTWEIGHT_BOLD : wxFONTWEIGHT_NORMAL,
        faceName: family);
    _dc.setFont(font);
    return _fonts[key] = (font, woTextAscent(_dc.getTextExtentEx('Hg')));
  }

  /// The width of [text], for [WoDrawing.measureText].
  double measure(String text, WoDrawingStyle style) {
    final WxFont font = _fontOf(style).$1;
    final double width;
    if (wxUsesNative()) {
      // as it is drawn, with kerning, which a WxDC does not know
      final WxGraphicsContext gc = _measuring ??= WxGraphicsContext.fromMemoryDC(_memory = WxMemoryDC(8, 8));
      gc.setFont(font, wxBLACK);
      // (on Windows its font is that of a screen with 96 dpi: _fontScale is 1 elsewhere)
      width = gc.getTextExtent(text).x * _fontScale;
      // (the drawing may be measured once more after the window)
      if (_isGone) _endMeasuring();
    } else {
      _dc.setFont(font);
      width = _dc.getTextExtent(text).x.toDouble();
    }
    return width * style.fontSize / _fontPixels;
  }

  WxMemoryDC? _memory;
  WxGraphicsContext? _measuring;

  // wxDart Native on Windows: the context must go before its DC, in which it ends drawing (Direct2D
  // reports an invalid handle otherwise). Left to the garbage collector they go in any order;
  // getBitmap() ends the context.
  void _endMeasuring() {
    _measuring = null;
    _memory?.getBitmap();
    _memory = null;
  }

  @override
  void drawText(WxGraphicsContext gc, WoDrawingTextRun run, WoDrawingMatrix matrix, double opacity) {
    final WoDrawingStyle style = run.style;
    final WoColour? colour = WxPathPainter.singleColour(style.fill) ?? WxPathPainter.singleColour(style.stroke);
    if (colour == null || !style.isVisible || style.fontSize <= 0) return;
    gc.pushState();
    WxPathPainter.transform(gc, matrix.times(WoDrawingMatrix.translation(run.x, run.y)));
    drawTextRun(gc, run, WxPathPainter.colourWith(colour, opacity * style.fillOpacity));
    gc.popState();
  }

  /// Draws [run] in [colour]; its baseline begins at the origin of [gc], whose unit is that of the
  /// drawing.
  void drawTextRun(WxGraphicsContext gc, WoDrawingTextRun run, WxColour colour) {
    final (WxFont font, double ascent) = _fontOf(run.style);
    // (a bitmap has 96 dpi in wxDart Native: its fonts are smaller than those of the window)
    final double dpi = _isBitmap && wxUsesNative() ? _fontScale : 1;
    final double scale = run.style.fontSize / _fontPixels * dpi;
    gc.scale(scale, scale);
    gc.setFont(font, colour);
    gc.drawText(run.text, -half, -ascent / dpi - half);
  }

  bool _isBitmap = false;

  // what is on its way
  final Set<Future<void>> _loading = <Future<void>>{};

  void _load(Future<void> what) {
    _loading.add(what);
    unawaited(what.whenComplete(() => _loading.remove(what)));
  }

  /// Completes when the fonts and pictures of [items] have arrived, or cannot be had.
  Future<void> load(List<WoDrawingItem> items) async {
    for (final WoDrawingItem item in items) {
      if (item.image != null) _pictureOf(item.source);
      for (final WoDrawingTextRun run in item.runs) {
        _fontOf(run.style);
      }
    }
    // (whole again: what has arrived while it was waited for)
    while (_loading.isNotEmpty) {
      await Future.wait(_loading.toList());
    }
  }

  // ---- Pictures ----

  // By the address with their data; null while they are read or if they cannot be.
  final Map<String, WxBitmap?> _pictures = <String, WxBitmap?>{};

  WxBitmap? _pictureOf(WoDrawingElement e) {
    final String href = e.attributes['href'] ?? e.attributes['xlink:href'] ?? '';
    if (!href.startsWith('data:image/') || href.startsWith('data:image/svg')) return null;
    if (_pictures.containsKey(href)) return _pictures[href];
    _pictures[href] = null;
    final Uint8List bytes;
    try {
      bytes = UriData.parse(href.replaceAll(RegExp(r'\s'), '')).contentAsBytes();
    } on FormatException {
      return null;
    }
    _load(wxLoadBitmapFromData(bytes).then((WxBitmap? bitmap) async {
      if (bitmap == null || !await bitmap.waitUntilOk() || _isGone) return;
      _pictures[href] = bitmap;
      onLoaded();
    }));
    return null;
  }

  // (wxDart has no opacity for bitmaps)
  @override
  void drawImage(WxGraphicsContext gc, WoDrawingItem item, WoDrawingMatrix matrix) {
    final WoDrawingRect place = item.image!;
    if (matrix.inverse == null) return;
    final WxBitmap? bitmap = _pictureOf(item.source);
    if (bitmap == null) {
      // a frame where it would be
      WxPathPainter.transform(gc, matrix);
      gc.setBrush(WxBrush(WxColour(128, 128, 128, alpha: 40)));
      gc.setPenWithConstantColour(WxColour(128, 128, 128), width: 1 / matrix.scale);
      gc.drawPath(pathOf(gc, WoDrawingPath.rectangle(place)));
      return;
    }
    double width = place.width, height = place.height;
    final String fit = (item.source.attributes['preserveAspectRatio'] ?? 'xMidYMid').trim();
    if (!fit.startsWith('none')) {
      final double x = width / bitmap.getWidth(), y = height / bitmap.getHeight();
      final double scale = fit.endsWith('slice') ? math.max(x, y) : math.min(x, y);
      width = bitmap.getWidth() * scale;
      height = bitmap.getHeight() * scale;
    }
    double part(String name) => fit.contains('${name}Min') ? 0 : (fit.contains('${name}Max') ? 1 : 0.5);
    WxPathPainter.transform(gc, matrix);
    if (fit.endsWith('slice')) gc.clip(place.left, place.top, place.width, place.height);
    gc.drawBitmap(gc.createBitmap(bitmap), place.left + (place.width - width) * part('x'),
        place.top + (place.height - height) * part('Y'), width, height);
  }
}
