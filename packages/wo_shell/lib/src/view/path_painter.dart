// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Draws the outlines of a drawing with a graphics context of wxDart.

import 'dart:math' as math;

import 'package:wo_drawing/wo_drawing.dart';
import 'package:wx_dart/wx_dart.dart';

/// Draws the shapes among the items of a [WoDrawing]: their fills, also with gradients, and their
/// lines. For texts and pictures, which need a window, there is `WxDrawingPainter` of wo_draw.
///
/// What wxDart has no means for looks different: a clip path is the rectangle around it,
/// a line with a gradient has the colour in its middle.
///
/// ```dart
/// WxPathPainter().paint(gc, drawing.items, WoDrawingMatrix.scaling(2, 2));
/// ```
class WxPathPainter {
  /// Creates the painter. [isExact] is for a context that takes coordinates as they are, like
  /// that of a PDF.
  WxPathPainter({this.isExact = false}) : half = isExact || wxUsesNative() ? 0 : 0.5;

  /// Whether the context takes coordinates as they are.
  final bool isExact;

  /// Web and Flutter move all coordinates but those of bitmaps by half a pixel, which
  /// the scale of the drawing would enlarge.
  final double half;

  /// Draws [items]; [view] goes from the coordinates of the drawing to those of [gc]. Nothing
  /// is drawn that is outside of [visible] (in those of [gc]). [moved] gives a transformation of
  /// an item in the coordinates of the drawing, while it is dragged. Everything is drawn with
  /// [opacity] in addition to its own.
  void paint(WxGraphicsContext gc, List<WoDrawingItem> items, WoDrawingMatrix view,
      {WoDrawingRect? visible, WoDrawingMatrix? Function(WoDrawingItem item)? moved, double opacity = 1}) {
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
        if (item.path != null) _drawShape(gc, item, matrix, item.opacity * opacity);
        if (item.image != null) drawImage(gc, item, matrix);
        for (final WoDrawingTextRun run in item.runs) {
          drawText(gc, run, matrix, item.opacity * opacity);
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
      gc.clip(rect.left - half, rect.top - half, rect.width - half, rect.height - half);
    }
    return true;
  }

  /// From here on the coordinates of [gc] are those before [m].
  static void transform(WxGraphicsContext gc, WoDrawingMatrix m) {
    final ({double turnBefore, double x, double y, double turnAfter}) parts = m.parts;
    gc.translate(m.e, m.f);
    if (parts.turnAfter != 0) gc.rotate(parts.turnAfter);
    gc.scale(parts.x, parts.y);
    if (parts.turnBefore != 0) gc.rotate(parts.turnBefore);
  }

  /// [path] for [gc].
  WxGraphicsPath pathOf(WxGraphicsContext gc, WoDrawingPath path) {
    final WxGraphicsPath result = gc.createPath();
    for (final WoDrawingSegment s in path.segments) {
      final double x = s.to.x - half, y = s.to.y - half;
      switch (s.kind) {
        case WoDrawingSegmentKind.move:
          result.moveTo(x, y);
        case WoDrawingSegmentKind.line:
          result.addLineTo(x, y);
        case WoDrawingSegmentKind.curve:
          result.addCurveToPoint(
              s.control1!.x - half, s.control1!.y - half, s.control2!.x - half, s.control2!.y - half, x, y);
        case WoDrawingSegmentKind.close:
          result.closeSubpath();
      }
    }
    return result;
  }

  /// [c] with [opacity] in addition to its own.
  static WxColour colourWith(WoColour c, double opacity) =>
      WxColour(c.red, c.green, c.blue, alpha: (c.alpha * opacity).round().clamp(0, 255));

  /// The colour of [paint], of a gradient one in its middle; null for none.
  static WoColour? singleColour(WoDrawingPaint paint) => switch (paint) {
        WoColourPaint(colour: final WoColour c) => c,
        WoGradientPaint(stops: final List<(WoColour, double)> stops) => stops[stops.length ~/ 2].$1,
        _ => null,
      };

  /// Draws the picture of [item]; here nothing.
  void drawImage(WxGraphicsContext gc, WoDrawingItem item, WoDrawingMatrix matrix) {}

  /// Draws a text; here nothing.
  void drawText(WxGraphicsContext gc, WoDrawingTextRun run, WoDrawingMatrix matrix, double opacity) {}

  void _drawShape(WxGraphicsContext gc, WoDrawingItem item, WoDrawingMatrix matrix, double itemOpacity) {
    if (matrix.inverse == null) return;
    final WoDrawingStyle style = item.style;
    final WoDrawingPath path = item.path!;
    final int rule = style.evenOdd ? wxODDEVEN_RULE : wxWINDING_RULE;
    final WoDrawingPaint fill = style.fill;
    final double opacity = itemOpacity * style.fillOpacity;
    gc.setPen(wxTRANSPARENT_PEN);
    final WoDrawingRect? area = path.bounds;
    if (area == null || area.width <= 0 || area.height <= 0) {
      // a straight line has nothing to fill (a PDF viewer would show a hairline)
    } else if (fill is WoGradientPaint) {
      _fillGradient(gc, path, fill, matrix, opacity, rule);
    } else if (fill is WoColourPaint) {
      gc.pushState();
      transform(gc, matrix);
      gc.setBrush(WxBrush(colourWith(fill.colour, opacity)));
      gc.fillPath(pathOf(gc, path), fillStyle: rule);
      gc.popState();
    }
    final WoColour? line = style.isStroked ? singleColour(style.stroke) : null;
    if (line == null) return;
    gc.pushState();
    transform(gc, matrix);
    final double width = style.strokeWidth;
    gc.setPenWithConstantColour(colourWith(line, itemOpacity * style.strokeOpacity),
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
    gc.strokePath(pathOf(gc, shown));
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
    final double large = isExact ? matrix.times(inner).scale : 1000;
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
        WxGraphicsGradientStops(colourWith(stops.first.$1, opacity), colourWith(stops.last.$1, opacity));
    for (final (WoColour colour, double at) in stops) {
      colours.add(colourWith(colour, opacity), at);
    }
    gc.pushState();
    transform(gc, matrix.times(inner));
    if (gradient.isRadial) {
      gc.setBrushWithRadialGradient(
          start.x - half, start.y - half, end.x - half, end.y - half, radius, colours);
    } else {
      gc.setBrushWithLinearGradient(start.x - half, start.y - half, end.x - half, end.y - half, colours);
    }
    gc.fillPath(pathOf(gc, shape), fillStyle: rule);
    gc.popState();
  }
}
