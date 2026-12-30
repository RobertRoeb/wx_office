part of '../wo_image.dart';

/// Pixels of an image selected in any shape: the smallest rectangle around
/// them, [rect], and which of its pixels belong to them.
///
/// A mask never changes; [movedTo] shares the shape with the new one.
///
/// ```dart
/// final WoImageMask? mask = WoImageMask.enclosedBy(
///     <({int x, int y})>[(x: 10, y: 10), (x: 60, y: 20), (x: 30, y: 70)], image.bounds);
/// if (mask != null) history.apply(WoClearRect(mask.rect, WoColour.white, mask: mask));
/// ```
final class WoImageMask {
  WoImageMask._(this.rect, this._inside);

  /// The pixels that a line through [points] encloses, and those of the line;
  /// it is closed from the last point to the first. Where the line crosses
  /// itself, all that it goes around counts. Only pixels in [area] count; null
  /// if there are none.
  static WoImageMask? enclosedBy(List<({int x, int y})> points, WoImageRect area) {
    WoImageRect all = const WoImageRect(0, 0, 0, 0);
    for (final ({int x, int y}) p in points) {
      all = all.union(WoImageRect(p.x, p.y, 1, 1));
    }
    final WoImageRect rect = all.intersect(area);
    if (rect.isEmpty) return null;
    final Uint8List inside = Uint8List(rect.width * rect.height);

    // where the sides cross the middle of each row, and in which direction
    final List<List<(double, int)>> crossings =
        List<List<(double, int)>>.generate(rect.height, (_) => <(double, int)>[]);
    for (int i = 0; i < points.length; i++) {
      final ({int x, int y}) a = points[i];
      final ({int x, int y}) b = points[(i + 1) % points.length];
      _eachPixelOfLine(a.x, a.y, b.x, b.y, (int x, int y) {
        if (x >= rect.left && x < rect.right && y >= rect.top && y < rect.bottom) {
          inside[(y - rect.top) * rect.width + x - rect.left] = 1;
        }
      });
      final int from = math.max(math.min(a.y, b.y), rect.top);
      final int to = math.min(math.max(a.y, b.y), rect.bottom);
      for (int y = from; y < to; y++) {
        crossings[y - rect.top].add((a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y), a.y < b.y ? 1 : -1));
      }
    }
    for (int row = 0; row < rect.height; row++) {
      final List<(double, int)> sides = crossings[row]
        ..sort(((double, int) a, (double, int) b) => a.$1.compareTo(b.$1));
      int around = 0;
      for (int i = 0; i + 1 < sides.length; i++) {
        around += sides[i].$2;
        if (around == 0) continue;
        final int from = math.max(sides[i].$1.ceil(), rect.left) - rect.left;
        final int to = math.min(sides[i + 1].$1.floor() + 1, rect.right) - rect.left;
        if (from < to) inside.fillRange(row * rect.width + from, row * rect.width + to, 1);
      }
    }
    return _tight(rect, inside);
  }

  /// The area around ([x], [y]) of [image] that has the same colour: all pixels
  /// connected with it left, right, above or below. A component may differ by up
  /// to [tolerance] (0 to 255) from the pixel at ([x], [y]). Null if that is not
  /// in the image.
  static WoImageMask? similarTo(WoImage image, int x, int y, {int tolerance = 0}) {
    if (!image.contains(x, y)) return null;
    final Uint8List p = image.pixels;
    final int w = image.width;
    final int h = image.height;
    final int first = (y * w + x) * 4;
    final int red = p[first];
    final int green = p[first + 1];
    final int blue = p[first + 2];
    final int alpha = p[first + 3];
    final Uint8List seen = Uint8List(w * h);
    bool matches(int i) {
      if (seen[i] != 0) return false;
      final int at = i * 4;
      return (p[at] - red).abs() <= tolerance &&
          (p[at + 1] - green).abs() <= tolerance &&
          (p[at + 2] - blue).abs() <= tolerance &&
          (p[at + 3] - alpha).abs() <= tolerance;
    }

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
    return _tight(image.bounds, seen);
  }

  // The mask with the smallest rectangle; null if no pixel is inside.
  static WoImageMask? _tight(WoImageRect rect, Uint8List inside) {
    int left = rect.width, right = -1, top = rect.height, bottom = -1;
    for (int y = 0; y < rect.height; y++) {
      final int row = y * rect.width;
      for (int x = 0; x < rect.width; x++) {
        if (inside[row + x] == 0) continue;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        bottom = y;
      }
    }
    if (right < 0) return null;
    final WoImageRect used = WoImageRect.fromCorners(left, top, right, bottom);
    if (used.width == rect.width && used.height == rect.height) return WoImageMask._(rect, inside);
    final Uint8List part = Uint8List(used.width * used.height);
    for (int y = 0; y < used.height; y++) {
      part.setRange(y * used.width, (y + 1) * used.width, inside, (used.top + y) * rect.width + used.left);
    }
    return WoImageMask._(WoImageRect(rect.left + used.left, rect.top + used.top, used.width, used.height), part);
  }

  /// The smallest rectangle around the pixels.
  final WoImageRect rect;

  // 1 for every pixel of [rect] that belongs to the mask, else 0; row by row
  final Uint8List _inside;

  /// Whether the pixel ([x], [y]) of the image belongs to the mask.
  bool contains(int x, int y) =>
      x >= rect.left &&
      y >= rect.top &&
      x < rect.right &&
      y < rect.bottom &&
      _inside[(y - rect.top) * rect.width + x - rect.left] != 0;

  /// The same shape with the top left corner of [rect] at ([x], [y]).
  WoImageMask movedTo(int x, int y) => WoImageMask._(WoImageRect(x, y, rect.width, rect.height), _inside);

  /// Whether [other] is this mask, maybe moved.
  bool hasShapeOf(WoImageMask other) => identical(_inside, other._inside);

  /// The part of the mask in [area], null if it has no pixels.
  WoImageMask? clippedTo(WoImageRect area) {
    final WoImageRect part = rect.intersect(area);
    if (part == rect) return this;
    if (part.isEmpty) return null;
    final Uint8List inside = Uint8List(part.width * part.height);
    for (int y = 0; y < part.height; y++) {
      final int from = (part.top - rect.top + y) * rect.width + part.left - rect.left;
      inside.setRange(y * part.width, (y + 1) * part.width, _inside, from);
    }
    return _tight(part, inside);
  }

  /// The pixels of [image] in the mask, as an image of the size of [rect],
  /// which must be inside [image]; around them it is transparent.
  WoImage copyFrom(WoImage image) {
    final WoImage result = image.copyRect(rect);
    for (int i = 0; i < _inside.length; i++) {
      if (_inside[i] == 0) result.pixels.fillRange(i * 4, i * 4 + 4, 0);
    }
    return result;
  }

  /// An image of the size of [rect]: the pixels of the mask in [colour], a
  /// chequered ground if that is transparent; around them it is transparent.
  WoImage filled(WoColour colour) {
    final WoImage result = WoImage(rect.width, rect.height, background: const WoColour(0, 0, 0, alpha: 0));
    for (int y = 0; y < rect.height; y++) {
      for (int x = 0; x < rect.width; x++) {
        if (_inside[y * rect.width + x] == 0) continue;
        result._setPixel(x, y, colour.alpha != 0 ? colour : _groundAt(rect.left + x, rect.top + y));
      }
    }
    return result;
  }

  // The chequered ground at a pixel of the image.
  static WoColour _groundAt(int x, int y) =>
      (x >> 3) + (y >> 3) & 1 == 1 ? WoColour.white : const WoColour(208, 208, 208);

  /// For the screen: [pixels], which show [area] of an image, above a chequered
  /// ground, and transparent around the mask. Drawn above the image it replaces
  /// only the pixels of the mask.
  WoImage cutOut(WoImage pixels, WoImageRect area) {
    final WoImage result = WoImage(area.width, area.height, background: const WoColour(0, 0, 0, alpha: 0));
    for (int y = 0; y < area.height; y++) {
      for (int x = 0; x < area.width; x++) {
        if (contains(area.left + x, area.top + y)) {
          result._setPixel(x, y, _groundAt(area.left + x, area.top + y));
        }
      }
    }
    final WoImage shown = pixels.copyRect(pixels.bounds);
    for (int i = 0; i < result.pixels.length; i += 4) {
      if (result.pixels[i + 3] == 0) shown.pixels[i + 3] = 0;
    }
    return result..blend(shown, 0, 0);
  }

  /// The line around the mask in black and white dashes, seen on every colour:
  /// an image one pixel larger than [rect] at each side, transparent
  /// elsewhere.
  WoImage outline() {
    final int width = rect.width + 2;
    final WoImage result = WoImage(width, rect.height + 2, background: const WoColour(0, 0, 0, alpha: 0));
    bool isIn(int x, int y) =>
        x >= 0 && y >= 0 && x < rect.width && y < rect.height && _inside[y * rect.width + x] != 0;
    for (int y = -1; y <= rect.height; y++) {
      for (int x = -1; x <= rect.width; x++) {
        if (isIn(x, y) || !(isIn(x - 1, y) || isIn(x + 1, y) || isIn(x, y - 1) || isIn(x, y + 1))) continue;
        // the dashes run along the line: where it rises to the right, x + y
        // stays the same
        int across = 0;
        int down = 0;
        for (int dy = -2; dy <= 2; dy++) {
          for (int dx = -2; dx <= 2; dx++) {
            if (!isIn(x + dx, y + dy)) continue;
            across += dx;
            down += dy;
          }
        }
        final int along = across * down > 0 ? x - y + rect.height : x + y;
        result._setPixel(x + 1, y + 1, (along + 2) & 4 == 0 ? WoColour.black : WoColour.white);
      }
    }
    return result;
  }

  // Sets the pixels of the mask that are in [image] to [colour].
  void _fill(WoImage image, WoColour colour) {
    final WoImageRect area = rect.intersect(image.bounds);
    for (int y = area.top; y < area.bottom; y++) {
      for (int x = area.left; x < area.right; x++) {
        if (contains(x, y)) image._setPixel(x, y, colour);
      }
    }
  }

  // Copies the pixels of [source] that are in the mask into [target]; both
  // show [area] of the image.
  void _copy(WoImage source, WoImage target, WoImageRect area) {
    int i = 0;
    for (int y = area.top; y < area.bottom; y++) {
      for (int x = area.left; x < area.right; x++, i += 4) {
        if (contains(x, y)) target.pixels.setRange(i, i + 4, source.pixels, i);
      }
    }
  }
}

// Calls [pixel] for every pixel of the line from ([x0], [y0]) to ([x1], [y1]),
// both included (Bresenham).
void _eachPixelOfLine(int x0, int y0, int x1, int y1, void Function(int x, int y) pixel) {
  final int dx = (x1 - x0).abs();
  final int dy = -(y1 - y0).abs();
  final int sx = x0 < x1 ? 1 : -1;
  final int sy = y0 < y1 ? 1 : -1;
  int error = dx + dy;
  int x = x0;
  int y = y0;
  while (true) {
    pixel(x, y);
    if (x == x1 && y == y1) return;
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
