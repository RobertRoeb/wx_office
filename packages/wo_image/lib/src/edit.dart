part of '../wo_image.dart';

/// A change of an image, applied with [WoImageHistory.apply].
///
/// | Edit | Draws |
/// | --- | --- |
/// | [WoDrawLine] | a straight line with a square brush |
/// | [WoDrawRectangle] | a rectangle: outline, filled, or both |
///
/// Coordinates are pixels and may lie outside the image: what is outside
/// is left out.
sealed class WoImageEdit {
  const WoImageEdit();

  /// The pixels the edit may change (empty when it is outside the image).
  WoImageRect bounds(WoImage image);

  void _apply(WoImage image);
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
