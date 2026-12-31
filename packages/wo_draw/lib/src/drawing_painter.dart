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
class WxDrawingPainter {
  /// Creates the painter for [window]. [onLoaded] is called when a font or a picture has arrived:
  /// measures are different then. [isExact] is for a context that takes coordinates as they are, like
  /// that of a PDF.
  WxDrawingPainter(this.window, {required this.onLoaded, bool isExact = false})
      : _isExact = isExact,
        _half = isExact || wxUsesNative() ? 0 : 0.5;

  final WxWindow window;
  final bool _isExact;
  final void Function() onLoaded;

  bool _isGone = false;

  /// To be called when the window goes: fonts and pictures may still be on their way.
  void dispose() => _isGone = true;

  // Web and Flutter move all coordinates but those of bitmaps by half a pixel, which
  // the scale of the drawing would enlarge.
  final double _half;

  /// Draws [items]; [view] goes from the coordinates of the drawing to those of [gc]. Nothing
  /// is drawn that is outside of [visible] (in those of [gc]). [moved] gives a transformation of
  /// an item in the coordinates of the drawing, while it is dragged. [isBitmap]: [gc] draws into a
  /// bitmap, not into the window.
  void paint(WxGraphicsContext gc, List<WoDrawingItem> items, WoDrawingMatrix view,
      {WoDrawingRect? visible, WoDrawingMatrix? Function(WoDrawingItem item)? moved, bool isBitmap = false}) {
    _isBitmap = isBitmap;
    for (final WoDrawingItem item in items) {
      if (!item.style.isVisible || item.opacity <= 0) continue;
      final WoDrawingMatrix? by = moved?.call(item);
      final WoDrawingMatrix outer = by == null ? view : view.times(by);
      final WoDrawingMatrix matrix = outer.times(item.matrix);
      if (visible != null && item.runs.isEmpty) {
        final WoDrawingRect? bounds = (item.path?.bounds ?? item.image)?.transformed(matrix);
        if (bounds == null) continue;
        // (as far as sharp corners go)
        final double line = item.style.isStroked ? item.style.strokeWidth * matrix.scale * 2 + 1 : 1;
        final WoDrawingRect all = bounds.inflated(line);
        if (all.left > visible.right || all.right < visible.left || all.top > visible.bottom || all.bottom < visible.top) {
          continue;
        }
      }
      gc.pushState();
      if (_clip(gc, item, outer)) {
        if (item.path != null) _drawShape(gc, item, matrix);
        if (item.image != null) _drawImage(gc, item, matrix);
        for (final WoDrawingTextRun run in item.runs) {
          _drawText(gc, run, matrix, item.opacity);
        }
      }
      gc.popState();
    }
  }

  // False if nothing is left.
  bool _clip(WxGraphicsContext gc, WoDrawingItem item, WoDrawingMatrix outer) {
    for (final List<(WoDrawingPath, bool)> clip in item.clips) {
      WoDrawingRect? rect;
      for (final (WoDrawingPath path, bool _) in clip) {
        final WoDrawingRect? r = path.transformed(outer).bounds;
        if (r != null) rect = rect == null ? r : rect.union(r);
      }
      if (rect == null || rect.width <= 0 || rect.height <= 0) return false;
      gc.clip(rect.left - _half, rect.top - _half, rect.width - _half, rect.height - _half);
    }
    return true;
  }

  // From here on the coordinates of [gc] are those before [m].
  static void _transform(WxGraphicsContext gc, WoDrawingMatrix m) {
    final ({double turnBefore, double x, double y, double turnAfter}) parts = m.parts;
    gc.translate(m.e, m.f);
    if (parts.turnAfter != 0) gc.rotate(parts.turnAfter);
    gc.scale(parts.x, parts.y);
    if (parts.turnBefore != 0) gc.rotate(parts.turnBefore);
  }

  WxGraphicsPath _pathOf(WxGraphicsContext gc, WoDrawingPath path) {
    final WxGraphicsPath result = gc.createPath();
    for (final WoDrawingSegment s in path.segments) {
      final double x = s.to.x - _half, y = s.to.y - _half;
      switch (s.kind) {
        case WoDrawingSegmentKind.move:
          result.moveTo(x, y);
        case WoDrawingSegmentKind.line:
          result.addLineTo(x, y);
        case WoDrawingSegmentKind.curve:
          result.addCurveToPoint(
              s.control1!.x - _half, s.control1!.y - _half, s.control2!.x - _half, s.control2!.y - _half, x, y);
        case WoDrawingSegmentKind.close:
          result.closeSubpath();
      }
    }
    return result;
  }

  static WxColour _colour(WoColour c, double opacity) =>
      WxColour(c.red, c.green, c.blue, alpha: (c.alpha * opacity).round().clamp(0, 255));

  static WoColour? _singleColour(WoDrawingPaint paint) => switch (paint) {
        WoColourPaint(colour: final WoColour c) => c,
        WoGradientPaint(stops: final List<(WoColour, double)> stops) => stops[stops.length ~/ 2].$1,
        _ => null,
      };

  void _drawShape(WxGraphicsContext gc, WoDrawingItem item, WoDrawingMatrix matrix) {
    if (matrix.inverse == null) return;
    final WoDrawingStyle style = item.style;
    final WoDrawingPath path = item.path!;
    final int rule = style.evenOdd ? wxODDEVEN_RULE : wxWINDING_RULE;
    final WoDrawingPaint fill = style.fill;
    final double opacity = item.opacity * style.fillOpacity;
    gc.setPen(wxTRANSPARENT_PEN);
    final WoDrawingRect? area = path.bounds;
    if (area == null || area.width <= 0 || area.height <= 0) {
      // a straight line has nothing to fill (a PDF viewer would show a hairline)
    } else if (fill is WoGradientPaint) {
      _fillGradient(gc, path, fill, matrix, opacity, rule);
    } else if (fill is WoColourPaint) {
      gc.pushState();
      _transform(gc, matrix);
      gc.setBrush(WxBrush(_colour(fill.colour, opacity)));
      gc.fillPath(_pathOf(gc, path), fillStyle: rule);
      gc.popState();
    }
    final WoColour? line = style.isStroked ? _singleColour(style.stroke) : null;
    if (line == null) return;
    gc.pushState();
    _transform(gc, matrix);
    final double width = style.strokeWidth;
    gc.setPenWithConstantColour(_colour(line, item.opacity * style.strokeOpacity),
        width: width,
        cap: switch (style.cap) {
          WoDrawingCap.butt => wxCAP_BUTT,
          WoDrawingCap.round => wxCAP_ROUND,
          WoDrawingCap.square => wxCAP_PROJECTING,
        },
        join: switch (style.join) {
          WoDrawingJoin.miter => wxJOIN_MITER,
          WoDrawingJoin.round => wxJOIN_ROUND,
          WoDrawingJoin.bevel => wxJOIN_BEVEL,
        });
    final WoDrawingPath shown = style.dashes.isEmpty
        ? path
        : path.dashed(style.dashes, offset: style.dashOffset, tolerance: 0.1 / matrix.scale);
    gc.strokePath(_pathOf(gc, shown));
    gc.popState();
  }

  // In the coordinates of the gradient: there it is a simple one, whatever its
  // transformation is.
  void _fillGradient(WxGraphicsContext gc, WoDrawingPath path, WoGradientPaint gradient, WoDrawingMatrix matrix,
      double opacity, int rule) {
    WoDrawingMatrix inner = gradient.matrix;
    if (gradient.ofBounds) {
      final WoDrawingRect? box = path.bounds;
      if (box == null) return;
      inner = WoDrawingMatrix(box.width, 0, 0, box.height, box.left, box.top).times(inner);
    }
    final WoDrawingMatrix? back = inner.inverse;
    if (back == null) return;
    // (a gradient from 0 to 1 is drawn a thousand times as large: some
    // graphics libraries round; in a PDF, where the numbers of a transformation have
    // four decimals, so that its scale is about 1)
    final double large = _isExact ? matrix.times(inner).scale : 1000;
    if (large <= 0) return;
    final WoDrawingMatrix enlarged = WoDrawingMatrix.scaling(large, large).times(back);
    inner = inner.times(WoDrawingMatrix.scaling(1 / large, 1 / large));
    final WoDrawingPath shape = path.transformed(enlarged);
    WoDrawingPoint start = WoDrawingPoint(gradient.start.x * large, gradient.start.y * large);
    WoDrawingPoint end = WoDrawingPoint(gradient.end.x * large, gradient.end.y * large);
    double radius = gradient.radius * large;

    // the periods that a repeated gradient needs
    int first = 0, last = 1;
    final WoDrawingRect? bounds = shape.bounds;
    if (gradient.spread != 'pad' && bounds != null) {
      final List<double> at = <double>[
        for (final (double x, double y) in <(double, double)>[
          (bounds.left, bounds.top), (bounds.right, bounds.top), (bounds.left, bounds.bottom), (bounds.right, bounds.bottom), //
        ])
          gradient.isRadial
              ? WoDrawingPoint(x, y).distanceTo(end) / radius
              : ((x - start.x) * (end.x - start.x) + (y - start.y) * (end.y - start.y)) /
                  ((end.x - start.x) * (end.x - start.x) + (end.y - start.y) * (end.y - start.y)),
      ];
      if (at.every((double v) => v.isFinite && v.abs() < 100)) {
        if (!gradient.isRadial) first = math.min(0, at.reduce(math.min).floor());
        last = math.max(1, at.reduce(math.max).ceil());
      }
    }
    final List<(WoColour, double)> stops = <(WoColour, double)>[
      for (int i = first; i < last; i++)
        for (final (WoColour colour, double at) in gradient.spread == 'reflect' && i.isOdd
            ? <(WoColour, double)>[for (final (WoColour c, double p) in gradient.stops.reversed) (c, 1 - p)]
            : gradient.stops)
          (colour, (i - first + at) / (last - first)),
    ];
    if (gradient.isRadial) {
      radius *= last;
    } else {
      final double dx = end.x - start.x, dy = end.y - start.y;
      end = WoDrawingPoint(start.x + dx * last, start.y + dy * last);
      start = WoDrawingPoint(start.x + dx * first, start.y + dy * first);
    }

    final WxGraphicsGradientStops colours =
        WxGraphicsGradientStops(_colour(stops.first.$1, opacity), _colour(stops.last.$1, opacity));
    for (final (WoColour colour, double at) in stops) {
      colours.add(_colour(colour, opacity), at);
    }
    gc.pushState();
    _transform(gc, matrix.times(inner));
    if (gradient.isRadial) {
      gc.setBrushWithRadialGradient(
          start.x - _half, start.y - _half, end.x - _half, end.y - _half, radius, colours);
    } else {
      gc.setBrushWithLinearGradient(start.x - _half, start.y - _half, end.x - _half, end.y - _half, colours);
    }
    gc.fillPath(_pathOf(gc, shape), fillStyle: rule);
    gc.popState();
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
    final WxTextExtent extent = _dc.getTextExtentEx('Hg');
    return _fonts[key] = (font, (extent.height - extent.descent - extent.externalLeading).toDouble());
  }

  /// The width of [text], for [WoDrawing.measureText].
  double measure(String text, WoDrawingStyle style) {
    final WxFont font = _fontOf(style).$1;
    final double width;
    if (wxUsesNative()) {
      // as it is drawn, with kerning, which a WxDC does not know
      _measuring.setFont(font, wxBLACK);
      // (on Windows its font is that of a screen with 96 dpi: _fontScale is 1 elsewhere)
      width = _measuring.getTextExtent(text).x * _fontScale;
    } else {
      _dc.setFont(font);
      width = _dc.getTextExtent(text).x.toDouble();
    }
    return width * style.fontSize / _fontPixels;
  }

  late final WxMemoryDC _memory = WxMemoryDC(8, 8);
  late final WxGraphicsContext _measuring = WxGraphicsContext.fromMemoryDC(_memory);

  void _drawText(WxGraphicsContext gc, WoDrawingTextRun run, WoDrawingMatrix matrix, double opacity) {
    final WoDrawingStyle style = run.style;
    final WoColour? colour = _singleColour(style.fill) ?? _singleColour(style.stroke);
    if (colour == null || !style.isVisible || style.fontSize <= 0) return;
    gc.pushState();
    _transform(gc, matrix.times(WoDrawingMatrix.translation(run.x, run.y)));
    drawTextRun(gc, run, _colour(colour, opacity * style.fillOpacity));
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
    gc.drawText(run.text, -_half, -ascent / dpi - _half);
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
  void _drawImage(WxGraphicsContext gc, WoDrawingItem item, WoDrawingMatrix matrix) {
    final WoDrawingRect place = item.image!;
    if (matrix.inverse == null) return;
    final WxBitmap? bitmap = _pictureOf(item.source);
    if (bitmap == null) {
      // a frame where it would be
      _transform(gc, matrix);
      gc.setBrush(WxBrush(WxColour(128, 128, 128, alpha: 40)));
      gc.setPenWithConstantColour(WxColour(128, 128, 128), width: 1 / matrix.scale);
      gc.drawPath(_pathOf(gc, WoDrawingPath.rectangle(place)));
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
    _transform(gc, matrix);
    if (fit.endsWith('slice')) gc.clip(place.left, place.top, place.width, place.height);
    gc.drawBitmap(gc.createBitmap(bitmap), place.left + (place.width - width) * part('x'),
        place.top + (place.height - height) * part('Y'), width, height);
  }
}
