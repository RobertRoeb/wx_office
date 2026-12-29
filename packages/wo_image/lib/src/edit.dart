part of '../wo_image.dart';

/// A change of an image, applied with [WoImageHistory.apply].
///
/// | Edit | Draws |
/// | --- | --- |
/// | [WoDrawLine] | a straight line with a square brush |
/// | [WoDrawRectangle] | a rectangle: outline, filled, or both |
/// | [WoDrawEllipse] | an ellipse: outline, filled, or both |
/// | [WoDrawPolygon] | a shape with straight sides: outline, filled, or both |
/// | [WoDrawPath] | a line by hand, also the eraser |
/// | [WoPlaceImage] | an image pasted, or a part of the image moved |
/// | [WoClearRect] | nothing: the background |
/// | [WoCropImage] | nothing: only a part is left |
/// | [WoFloodFill] | fills an area of one colour |
/// | [WoFilterImage] | nothing: changes the pixels with a [WoImageFilter] |
/// | [WoEditGroup] | several edits as one step |
///
/// Coordinates are pixels and may lie outside the image: what is outside
/// is left out.
sealed class WoImageEdit {
  const WoImageEdit();

  /// The pixels the edit may change (empty when it is outside the image).
  WoImageRect bounds(WoImage image);

  void _apply(WoImage image);

  // The changed image if the edit changes its size, else null: then [_apply]
  // changes the pixels.
  WoImage? _resized(WoImage image) => null;
}

/// A line from ([x0], [y0]) to ([x1], [y1]), both included, drawn with a
/// square brush of [width] pixels in [colour] (without anti-aliasing, as
/// in a pixel paint program).
final class WoDrawLine extends WoImageEdit {
  /// Creates the edit; [width] is at least 1.
  const WoDrawLine(this.x0, this.y0, this.x1, this.y1, {required this.colour, this.width = 1});

  final int x0;
  final int y0;
  final int x1;
  final int y1;
  final WoColour colour;
  final int width;

  // the brush covers this many pixels before and after the point
  int get _before => (width - 1) ~/ 2;
  int get _after => width ~/ 2;

  @override
  WoImageRect bounds(WoImage image) {
    final WoImageRect line = WoImageRect.fromCorners(x0, y0, x1, y1);
    return WoImageRect(line.left - _before, line.top - _before, line.width + _before + _after,
            line.height + _before + _after)
        .intersect(image.bounds);
  }

  @override
  void _apply(WoImage image) {
    // Bresenham
    final int dx = (x1 - x0).abs();
    final int dy = -(y1 - y0).abs();
    final int sx = x0 < x1 ? 1 : -1;
    final int sy = y0 < y1 ? 1 : -1;
    int error = dx + dy;
    int x = x0;
    int y = y0;
    final int size = width < 1 ? 1 : width;
    while (true) {
      image.fill(WoImageRect(x - _before, y - _before, size, size), colour);
      if (x == x1 && y == y1) {
        break;
      }
      final int twice = 2 * error;
      if (twice >= dy) {
        error += dy;
        x += sx;
      }
      if (twice <= dx) {
        error += dx;
        y += sy;
      }
    }
  }
}

/// A rectangle with the corners ([x0], [y0]) and ([x1], [y1]), both
/// included: an outline of [width] pixels in [colour] inside the
/// rectangle, filled with [fill] if that is not null. Without an outline
/// ([colour] null) only the fill is drawn.
final class WoDrawRectangle extends WoImageEdit {
  /// Creates the edit.
  const WoDrawRectangle(this.x0, this.y0, this.x1, this.y1, {this.colour, this.width = 1, this.fill});

  final int x0;
  final int y0;
  final int x1;
  final int y1;
  final WoColour? colour;
  final int width;
  final WoColour? fill;

  @override
  WoImageRect bounds(WoImage image) => WoImageRect.fromCorners(x0, y0, x1, y1).intersect(image.bounds);

  @override
  void _apply(WoImage image) {
    final WoImageRect rect = WoImageRect.fromCorners(x0, y0, x1, y1);
    final WoColour? inside = fill;
    if (inside != null) {
      image.fill(rect, inside);
    }
    final WoColour? outline = colour;
    if (outline == null) {
      return;
    }
    final int w = width < 1 ? 1 : width;
    image.fill(WoImageRect(rect.left, rect.top, rect.width, w), outline);
    image.fill(WoImageRect(rect.left, rect.bottom - w, rect.width, w), outline);
    image.fill(WoImageRect(rect.left, rect.top, w, rect.height), outline);
    image.fill(WoImageRect(rect.right - w, rect.top, w, rect.height), outline);
  }
}

/// A line drawn by hand through [points], with a square brush of [width]
/// pixels in [colour]. The eraser is the same with the colour of the
/// background: the alpha of [colour] is copied, not blended.
final class WoDrawPath extends WoImageEdit {
  /// Creates the edit; one point is a dot.
  const WoDrawPath(this.points, {required this.colour, this.width = 1});

  /// The points in their order.
  final List<({int x, int y})> points;

  /// The colour and the size of the brush.
  final WoColour colour;
  final int width;

  Iterable<WoDrawLine> get _lines sync* {
    for (int i = 0; i < points.length; i++) {
      final ({int x, int y}) from = points[i == 0 ? 0 : i - 1];
      yield WoDrawLine(from.x, from.y, points[i].x, points[i].y, colour: colour, width: width);
    }
  }

  @override
  WoImageRect bounds(WoImage image) {
    WoImageRect result = const WoImageRect(0, 0, 0, 0);
    for (final WoDrawLine line in _lines) {
      result = result.union(line.bounds(image));
    }
    return result;
  }

  @override
  void _apply(WoImage image) {
    for (final WoDrawLine line in _lines) {
      line._apply(image);
    }
  }
}

/// An ellipse in the rectangle with the corners ([x0], [y0]) and ([x1],
/// [y1]), both included: an outline of [width] pixels in [colour] inside it,
/// filled with [fill] if that is not null.
final class WoDrawEllipse extends WoImageEdit {
  /// Creates the edit.
  const WoDrawEllipse(this.x0, this.y0, this.x1, this.y1, {this.colour, this.width = 1, this.fill});

  final int x0;
  final int y0;
  final int x1;
  final int y1;
  final WoColour? colour;
  final int width;
  final WoColour? fill;

  @override
  WoImageRect bounds(WoImage image) => WoImageRect.fromCorners(x0, y0, x1, y1).intersect(image.bounds);

  // The columns of [row] in the ellipse that fills [rect]: the first one and
  // the one after the last.
  static (int, int) _span(WoImageRect rect, int row) {
    if (rect.isEmpty || row < rect.top || row >= rect.bottom) return (0, 0);
    final double y = (2 * (row - rect.top) + 1) / rect.height - 1;
    final double half = rect.width / 2 * math.sqrt(1 - y * y);
    final double middle = rect.left + rect.width / 2;
    // the pixels whose centre is inside; at least one in every row
    final int from = (middle - half - 0.5).ceil();
    final int to = (middle + half - 0.5).floor() + 1;
    return to > from ? (from, to) : (middle.floor(), middle.floor() + 1);
  }

  @override
  void _apply(WoImage image) {
    final WoImageRect rect = WoImageRect.fromCorners(x0, y0, x1, y1);
    final WoColour? inside = fill;
    final WoColour? outline = colour;
    final int w = width < 1 ? 1 : width;
    final WoImageRect inner = WoImageRect(rect.left + w, rect.top + w, rect.width - 2 * w, rect.height - 2 * w);
    final WoImageRect rows = rect.intersect(image.bounds);
    for (int y = rows.top; y < rows.bottom; y++) {
      final (int from, int to) = _span(rect, y);
      if (inside != null) image.fill(WoImageRect(from, y, to - from, 1), inside);
      if (outline == null) continue;
      final (int, int) free = _span(inner, y);
      // (at least one pixel at each side)
      (int, int) hole = (math.max(free.$1, from + 1), math.min(free.$2, to - 1));
      if (hole.$1 >= hole.$2) {
        image.fill(WoImageRect(from, y, to - from, 1), outline);
        continue;
      }
      // where the ellipse is flat, the next rows outwards begin further in
      final (int, int) above = _span(rect, y - 1);
      final (int, int) below = _span(rect, y + 1);
      final int a = math.max(above.$1, below.$1);
      final int b = math.min(above.$2, below.$2);
      hole = (math.max(hole.$1, math.min(a, hole.$2)), math.min(hole.$2, math.max(b, hole.$1)));
      image.fill(WoImageRect(from, y, hole.$1 - from, 1), outline);
      image.fill(WoImageRect(hole.$2, y, to - hole.$2, 1), outline);
    }
  }
}

/// A shape with straight sides between [points] and from the last one to the
/// first: an outline of [width] pixels in [colour] along the sides, filled
/// with [fill] if that is not null. Where the sides cross, what they enclose
/// an even number of times is not filled.
final class WoDrawPolygon extends WoImageEdit {
  /// Creates the edit; three points or more.
  const WoDrawPolygon(this.points, {this.colour, this.width = 1, this.fill});

  /// The corners in their order.
  final List<({int x, int y})> points;

  final WoColour? colour;
  final int width;
  final WoColour? fill;

  WoDrawPath? get _outline {
    final WoColour? outline = colour;
    return outline == null || points.isEmpty
        ? null
        : WoDrawPath(<({int x, int y})>[...points, points.first], colour: outline, width: width);
  }

  @override
  WoImageRect bounds(WoImage image) {
    WoImageRect result = const WoImageRect(0, 0, 0, 0);
    if (fill != null) {
      for (final ({int x, int y}) p in points) {
        result = result.union(WoImageRect(p.x, p.y, 1, 1));
      }
    }
    return result.intersect(image.bounds).union(_outline?.bounds(image) ?? const WoImageRect(0, 0, 0, 0));
  }

  @override
  void _apply(WoImage image) {
    final WoColour? inside = fill;
    if (inside != null) {
      int top = image.height;
      int bottom = 0;
      for (final ({int x, int y}) p in points) {
        top = math.min(top, p.y);
        bottom = math.max(bottom, p.y);
      }
      for (int y = math.max(0, top); y <= math.min(bottom, image.height - 1); y++) {
        // where the middle of the row crosses the sides
        final List<double> crossings = <double>[];
        for (int i = 0; i < points.length; i++) {
          final ({int x, int y}) a = points[i];
          final ({int x, int y}) b = points[(i + 1) % points.length];
          if ((a.y <= y) == (b.y <= y)) continue;
          crossings.add(a.x + (y + 0.5 - a.y) * (b.x - a.x) / (b.y - a.y));
        }
        crossings.sort();
        for (int i = 0; i + 1 < crossings.length; i += 2) {
          final int from = (crossings[i] - 0.5).ceil();
          final int to = (crossings[i + 1] - 0.5).ceil();
          image.fill(WoImageRect(from, y, math.max(0, to - from), 1), inside);
        }
      }
    }
    _outline?._apply(image);
  }
}

/// Several [edits], one after the other, as one step for undo. None of them
/// may change the size of the image.
final class WoEditGroup extends WoImageEdit {
  /// Creates the edit.
  const WoEditGroup(this.edits);

  /// The edits in their order.
  final List<WoImageEdit> edits;

  @override
  WoImageRect bounds(WoImage image) {
    WoImageRect result = const WoImageRect(0, 0, 0, 0);
    for (final WoImageEdit edit in edits) {
      // (what it fills depends on the edits before it)
      if (edit is WoFloodFill) return image.bounds;
      result = result.union(edit.bounds(image));
    }
    return result;
  }

  @override
  void _apply(WoImage image) {
    for (final WoImageEdit edit in edits) {
      edit._apply(image);
    }
  }
}

/// Fills the area around ([x], [y]) that has the same colour with [colour]:
/// all pixels connected with it left, right, above or below. A component may
/// differ by up to [tolerance] from the pixel clicked, for the noise of
/// photos and JPEG files.
final class WoFloodFill extends WoImageEdit {
  /// Creates the edit.
  const WoFloodFill(this.x, this.y, {required this.colour, this.tolerance = 0});

  final int x;
  final int y;
  final WoColour colour;
  final int tolerance;

  @override
  WoImageRect bounds(WoImage image) => _fill(image, change: false);

  @override
  void _apply(WoImage image) => _fill(image, change: true);

  // Finds the area, returns the rectangle around it.
  WoImageRect _fill(WoImage image, {required bool change}) {
    const WoImageRect nothing = WoImageRect(0, 0, 0, 0);
    if (!image.contains(x, y)) return nothing;
    final WoColour old = image.pixel(x, y);
    if (old == colour && tolerance == 0) return nothing;
    final Uint8List p = image.pixels;
    final int w = image.width;
    final int h = image.height;
    final Uint8List seen = Uint8List(w * h);
    bool matches(int i) {
      if (seen[i] != 0) return false;
      final int at = i * 4;
      return (p[at] - old.red).abs() <= tolerance &&
          (p[at + 1] - old.green).abs() <= tolerance &&
          (p[at + 2] - old.blue).abs() <= tolerance &&
          (p[at + 3] - old.alpha).abs() <= tolerance;
    }

    int left = x, right = x, top = y, bottom = y;
    final List<int> open = <int>[y * w + x];
    while (open.isNotEmpty) {
      final int i = open.removeLast();
      if (!matches(i)) continue;
      final int row = i ~/ w * w;
      int from = i;
      while (from > row && matches(from - 1)) {
        from--;
      }
      int to = i;
      while (to < row + w - 1 && matches(to + 1)) {
        to++;
      }
      left = math.min(left, from - row);
      right = math.max(right, to - row);
      top = math.min(top, row ~/ w);
      bottom = math.max(bottom, row ~/ w);
      seen.fillRange(from, to + 1, 1);
      // one start for every stretch above and below
      for (final int next in <int>[if (row > 0) -w, if (row < (h - 1) * w) w]) {
        bool before = false;
        for (int j = from + next; j <= to + next; j++) {
          final bool now = matches(j);
          if (now && !before) open.add(j);
          before = now;
        }
      }
    }
    if (change) {
      for (int row = top; row <= bottom; row++) {
        for (int i = row * w + left; i <= row * w + right; i++) {
          if (seen[i] == 0) continue;
          p[i * 4] = colour.red;
          p[i * 4 + 1] = colour.green;
          p[i * 4 + 2] = colour.blue;
          p[i * 4 + 3] = colour.alpha;
        }
      }
    }
    return WoImageRect.fromCorners(left, top, right, bottom);
  }
}

/// Puts [part] with its top left corner at ([x], [y]): pasting. Where it is
/// transparent, what is below stays visible. What lies outside is left out;
/// with [size] the image is enlarged to at least that size before, to the
/// right and at the bottom, in [background].
///
/// Moving a part of the image: [clear] is where it was, filled with
/// [background] before.
final class WoPlaceImage extends WoImageEdit {
  /// Creates the edit.
  const WoPlaceImage(this.part, this.x, this.y, {this.clear, this.size, this.background = WoColour.white});

  /// What is placed.
  final WoImage part;

  final int x;
  final int y;
  final WoImageRect? clear;
  final ({int width, int height})? size;
  final WoColour background;

  /// The same at another place.
  WoPlaceImage movedTo(int x, int y) =>
      WoPlaceImage(part, x, y, clear: clear, size: size, background: background);

  /// Where it is.
  WoImageRect get rect => WoImageRect(x, y, part.width, part.height);

  @override
  WoImage? _resized(WoImage image) {
    final int width = math.max(image.width, size?.width ?? 0);
    final int height = math.max(image.height, size?.height ?? 0);
    if (width == image.width && height == image.height) return null;
    final WoImage result = WoImage(width, height, background: background)..paste(image, 0, 0);
    _apply(result);
    return result;
  }

  @override
  WoImageRect bounds(WoImage image) =>
      rect.intersect(image.bounds).union((clear ?? const WoImageRect(0, 0, 0, 0)).intersect(image.bounds));

  @override
  void _apply(WoImage image) {
    final WoImageRect? cleared = clear;
    if (cleared != null) image.fill(cleared, background);
    image.blend(part, x, y);
  }
}

/// Fills [rect] with [colour], without blending: deleting a selected part.
final class WoClearRect extends WoImageEdit {
  /// Creates the edit.
  const WoClearRect(this.rect, this.colour);

  final WoImageRect rect;
  final WoColour colour;

  @override
  WoImageRect bounds(WoImage image) => rect.intersect(image.bounds);

  @override
  void _apply(WoImage image) => image.fill(rect, colour);
}

/// Leaves only [rect] of the image, which gets that size.
final class WoCropImage extends WoImageEdit {
  /// Creates the edit; what of [rect] lies outside the image is left out.
  const WoCropImage(this.rect);

  final WoImageRect rect;

  @override
  WoImageRect bounds(WoImage image) {
    final WoImageRect area = rect.intersect(image.bounds);
    return area == image.bounds ? const WoImageRect(0, 0, 0, 0) : area;
  }

  @override
  WoImage? _resized(WoImage image) => image.copyRect(rect.intersect(image.bounds));

  @override
  void _apply(WoImage image) => throw StateError('makes a new image');
}
