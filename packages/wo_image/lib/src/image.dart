part of '../wo_image.dart';

/// An error in reading an image.
class WoImageException implements Exception {
  /// Creates the exception with an English [message].
  WoImageException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'WoImageException: $message';
}

/// A colour with red, green, blue and alpha from 0 to 255.
final class WoColour {
  /// Creates a colour; [alpha] 255 is opaque.
  const WoColour(this.red, this.green, this.blue, {this.alpha = 255});

  /// Opaque black.
  static const WoColour black = WoColour(0, 0, 0);

  /// Opaque white.
  static const WoColour white = WoColour(255, 255, 255);

  /// The components, each from 0 to 255.
  final int red;
  final int green;
  final int blue;
  final int alpha;

  @override
  bool operator ==(Object other) =>
      other is WoColour && other.red == red && other.green == green && other.blue == blue && other.alpha == alpha;

  @override
  int get hashCode => Object.hash(red, green, blue, alpha);

  @override
  String toString() => 'WoColour($red, $green, $blue, alpha: $alpha)';
}

/// A rectangle of pixels: [left] and [top] are included, [width] and
/// [height] count pixels.
final class WoImageRect {
  /// Creates a rectangle.
  const WoImageRect(this.left, this.top, this.width, this.height);

  /// The rectangle from ([x0], [y0]) to ([x1], [y1]), both corners
  /// included, in any order.
  factory WoImageRect.fromCorners(int x0, int y0, int x1, int y1) {
    final int left = x0 < x1 ? x0 : x1;
    final int top = y0 < y1 ? y0 : y1;
    return WoImageRect(left, top, (x1 - x0).abs() + 1, (y1 - y0).abs() + 1);
  }

  final int left;
  final int top;
  final int width;
  final int height;

  /// The first column and row right of and below the rectangle.
  int get right => left + width;
  int get bottom => top + height;

  /// Whether the rectangle has no pixels.
  bool get isEmpty => width <= 0 || height <= 0;

  /// The pixels that are in both rectangles (may be empty).
  WoImageRect intersect(WoImageRect other) {
    final int l = left > other.left ? left : other.left;
    final int t = top > other.top ? top : other.top;
    final int r = right < other.right ? right : other.right;
    final int b = bottom < other.bottom ? bottom : other.bottom;
    return WoImageRect(l, t, r > l ? r - l : 0, b > t ? b - t : 0);
  }

  @override
  bool operator ==(Object other) =>
      other is WoImageRect && other.left == left && other.top == top && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() => 'WoImageRect($left, $top, $width, $height)';
}

/// An image of [width] × [height] pixels, four bytes each (red, green,
/// blue, alpha), row by row from the top.
///
/// Change the pixels of an image that the user edits only through a
/// [WoImageHistory], so that every change can be undone.
final class WoImage {
  /// A new image filled with [background].
  WoImage(this.width, this.height, {WoColour background = WoColour.white})
      : pixels = Uint8List(_byteCount(width, height)) {
    fill(bounds, background);
  }

  /// An image with a copy of [rgba] (four bytes per pixel).
  factory WoImage.fromRgba(int width, int height, Uint8List rgba) {
    if (rgba.length != _byteCount(width, height)) {
      throw WoImageException('$width × $height pixels need ${width * height * 4} bytes, not ${rgba.length}');
    }
    return WoImage._(width, height, Uint8List.fromList(rgba));
  }

  /// Reads a PNG file; throws a [WoImageException] if it is none.
  factory WoImage.readPng(Uint8List bytes) {
    final img.Image? decoded;
    try {
      decoded = img.PngDecoder().decode(bytes);
    } on Object catch (e) {
      throw WoImageException('not a PNG file ($e)');
    }
    if (decoded == null) {
      throw WoImageException('not a PNG file');
    }
    // palette, grey, 16 bits: all become 8 bit RGBA
    // with alpha: kept (the alpha argument of convert would replace it)
    final bool hasAlpha = decoded.numChannels == 4 || (decoded.hasPalette && decoded.palette!.numChannels == 4);
    final img.Image rgba = hasAlpha
        ? decoded.convert(format: img.Format.uint8, numChannels: 4)
        : decoded.convert(format: img.Format.uint8, numChannels: 4, alpha: 255);
    return WoImage._(rgba.width, rgba.height,
        Uint8List.fromList(rgba.getBytes(order: img.ChannelOrder.rgba)));
  }

  WoImage._(this.width, this.height, this.pixels);

  static int _byteCount(int width, int height) {
    if (width <= 0 || height <= 0) {
      throw WoImageException('an image needs at least one pixel, not $width × $height');
    }
    return width * height * 4;
  }

  /// The size in pixels.
  final int width;
  final int height;

  /// The pixels: red, green, blue and alpha of each, row by row.
  final Uint8List pixels;

  /// The whole image.
  WoImageRect get bounds => WoImageRect(0, 0, width, height);

  /// Whether ([x], [y]) is a pixel of the image.
  bool contains(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  /// The colour of the pixel at ([x], [y]), which must be in the image.
  WoColour pixel(int x, int y) {
    final int i = (y * width + x) * 4;
    return WoColour(pixels[i], pixels[i + 1], pixels[i + 2], alpha: pixels[i + 3]);
  }

  /// Sets the pixels of [rect] that are in the image to [colour] (no
  /// blending: the alpha of [colour] is copied).
  void fill(WoImageRect rect, WoColour colour) {
    final WoImageRect area = rect.intersect(bounds);
    for (int y = area.top; y < area.bottom; y++) {
      int i = (y * width + area.left) * 4;
      for (int x = area.left; x < area.right; x++) {
        pixels[i] = colour.red;
        pixels[i + 1] = colour.green;
        pixels[i + 2] = colour.blue;
        pixels[i + 3] = colour.alpha;
        i += 4;
      }
    }
  }

  /// A new image with the pixels of [rect], which must be inside this one.
  WoImage copyRect(WoImageRect rect) {
    final Uint8List copy = Uint8List(rect.width * rect.height * 4);
    for (int row = 0; row < rect.height; row++) {
      final int from = ((rect.top + row) * width + rect.left) * 4;
      copy.setRange(row * rect.width * 4, (row + 1) * rect.width * 4, pixels, from);
    }
    return WoImage._(rect.width, rect.height, copy);
  }

  /// Copies [source] into this image with its top left corner at ([x],
  /// [y]); what is outside is left out.
  void paste(WoImage source, int x, int y) {
    final WoImageRect area = WoImageRect(x, y, source.width, source.height).intersect(bounds);
    for (int row = area.top; row < area.bottom; row++) {
      final int from = ((row - y) * source.width + (area.left - x)) * 4;
      final int to = (row * width + area.left) * 4;
      pixels.setRange(to, to + area.width * 4, source.pixels, from);
    }
  }

  /// A new image turned clockwise by [quarters] × 90° (negative: the other
  /// way).
  WoImage turned(int quarters) {
    final int q = quarters % 4;
    final Uint32List from = Uint32List.sublistView(pixels);
    final Uint32List to = Uint32List(width * height);
    int i = 0;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        to[switch (q) {
          1 => x * height + height - 1 - y,
          2 => (height - 1 - y) * width + width - 1 - x,
          3 => (width - 1 - x) * height + y,
          _ => i,
        }] = from[i];
        i++;
      }
    }
    return WoImage._(q.isOdd ? height : width, q.isOdd ? width : height, Uint8List.sublistView(to));
  }

  /// A new image mirrored left to right, top to bottom, or both.
  WoImage mirrored({bool horizontal = false, bool vertical = false}) {
    final Uint32List from = Uint32List.sublistView(pixels);
    final Uint32List to = Uint32List(width * height);
    int i = 0;
    for (int y = 0; y < height; y++) {
      final int row = (vertical ? height - 1 - y : y) * width;
      for (int x = 0; x < width; x++) {
        to[row + (horizontal ? width - 1 - x : x)] = from[i++];
      }
    }
    return WoImage._(width, height, Uint8List.sublistView(to));
  }

  /// The image as a JPEG file: smaller than PNG for photos, but not exactly
  /// the same pixels, and without transparency.
  Uint8List writeJpeg({int quality = 95}) {
    final img.Image image = img.Image.fromBytes(
        width: width, height: height, bytes: pixels.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
    return img.encodeJpg(image, quality: quality);
  }

  /// The image as a PNG file.
  Uint8List writePng() {
    final img.Image image = img.Image.fromBytes(
        width: width, height: height, bytes: pixels.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
    return img.PngEncoder().encode(image);
  }
}
