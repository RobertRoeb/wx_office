part of '../wo_image.dart';

/// Computes new pixels from the pixels of an image.
///
/// | Filter | Does |
/// | --- | --- |
/// | [WoGrayscaleFilter] | takes the colour away |
/// | [WoInvertFilter] | the negative |
/// | [WoAdjustFilter] | brightness, contrast and saturation |
/// | [WoBlurFilter] | blurs, in the same time for every radius |
/// | [WoPixelateFilter] | squares of one colour |
///
/// [filtered] computes a part of the result, for a preview; [WoFilterImage]
/// is the edit. The filters work on the bytes. package:image is as fast where
/// it does so too (greyscale, a small blur, brightness and contrast), but slow
/// where it goes through its pixel objects and HSV (saturation), and its blur
/// takes longer the larger the radius is. These filters also count a
/// transparent pixel as nothing where pixels are mixed, whatever its colour.
///
/// ```dart
/// history.apply(const WoFilterImage(WoBlurFilter(8), WoImageRect(10, 10, 200, 100)));
/// ```
sealed class WoImageFilter {
  const WoImageFilter();

  /// The pixels of [part] after the filter was applied to [area] of [image],
  /// the same as in the whole result. [image] does not change. [part] is
  /// inside [area], and that in the image; they are not empty.
  WoImage filtered(WoImage image, WoImageRect part, WoImageRect area) {
    final WoImageRect needed = _needed(part, area).intersect(image.bounds);
    final WoImage result = image.copyRect(needed);
    _run(result);
    return needed == part
        ? result
        : result.copyRect(WoImageRect(part.left - needed.left, part.top - needed.top, part.width, part.height));
  }

  // What has to be known of the image for [part].
  WoImageRect _needed(WoImageRect part, WoImageRect area) => part;

  // Changes all pixels of [image].
  void _run(WoImage image);
}

/// Applies [filter] to [area] of the image, with [mask] only to its pixels.
final class WoFilterImage extends WoImageEdit {
  /// Creates the edit; what of [area] lies outside the image is left out.
  const WoFilterImage(this.filter, this.area, {this.mask});

  final WoImageFilter filter;
  final WoImageRect area;
  final WoImageMask? mask;

  /// The pixels of [part] after this edit; [image] does not change. [part] is
  /// inside [area] and the image, and not empty.
  WoImage filtered(WoImage image, WoImageRect part) {
    final WoImage all = filter.filtered(image, part, bounds(image));
    final WoImageMask? shape = mask;
    if (shape == null) return all;
    final WoImage result = image.copyRect(part);
    shape._copy(all, result, part);
    return result;
  }

  @override
  WoImageRect bounds(WoImage image) => area.intersect(image.bounds);

  @override
  void _apply(WoImage image) {
    final WoImageRect rect = bounds(image);
    if (!rect.isEmpty) image.paste(filtered(image, rect), rect.left, rect.top);
  }
}

/// Every pixel becomes the grey that is as bright as its colour.
final class WoGrayscaleFilter extends WoImageFilter {
  /// Creates the filter.
  const WoGrayscaleFilter();

  @override
  void _run(WoImage image) {
    final Uint8List p = image.pixels;
    for (int i = 0; i < p.length; i += 4) {
      final int grey = (299 * p[i] + 587 * p[i + 1] + 114 * p[i + 2] + 500) ~/ 1000;
      p[i] = grey;
      p[i + 1] = grey;
      p[i + 2] = grey;
    }
  }
}

/// The negative: black becomes white, red cyan.
final class WoInvertFilter extends WoImageFilter {
  /// Creates the filter.
  const WoInvertFilter();

  @override
  void _run(WoImage image) {
    final Uint8List p = image.pixels;
    for (int i = 0; i < p.length; i += 4) {
      p[i] = 255 - p[i];
      p[i + 1] = 255 - p[i + 1];
      p[i + 2] = 255 - p[i + 2];
    }
  }
}

/// Changes [brightness], [contrast] and [saturation], each from -100 to 100;
/// 0 leaves it as it is.
///
/// At -100 the image is black, all of the same grey, or without colour; at
/// 100 it is twice as bright, and so on.
final class WoAdjustFilter extends WoImageFilter {
  /// Creates the filter.
  const WoAdjustFilter({this.brightness = 0, this.contrast = 0, this.saturation = 0});

  final int brightness;
  final int contrast;
  final int saturation;

  static double _factor(int percent) => 1 + percent.clamp(-100, 100) / 100;

  @override
  void _run(WoImage image) {
    // component = component * own + luminance * common + always
    final double c = _factor(contrast);
    final double all = _factor(brightness) * c;
    final double own = all * _factor(saturation);
    final double common = all - own;
    // (0.5: rounded)
    final double always = 127.5 * (1 - c) + 0.5;
    int byte(double value) => value <= 0
        ? 0
        : value >= 255
            ? 255
            : value.toInt();
    final Uint8List p = image.pixels;
    for (int i = 0; i < p.length; i += 4) {
      final int red = p[i];
      final int green = p[i + 1];
      final int blue = p[i + 2];
      final double rest = (0.299 * red + 0.587 * green + 0.114 * blue) * common + always;
      p[i] = byte(red * own + rest);
      p[i + 1] = byte(green * own + rest);
      p[i + 2] = byte(blue * own + rest);
    }
  }
}

/// Blurs: every pixel becomes a mean of those up to [radius] pixels away, the
/// near ones count more. Around a selected area the pixels outside of it count
/// too, but do not change.
///
/// Three means of a row and a column, one after the other, are nearly a
/// Gaussian blur.
final class WoBlurFilter extends WoImageFilter {
  /// Creates the filter; with a [radius] of 0 nothing changes.
  const WoBlurFilter(this.radius);

  final int radius;

  @override
  WoImageRect _needed(WoImageRect part, WoImageRect area) =>
      WoImageRect(part.left - radius, part.top - radius, part.width + 2 * radius, part.height + 2 * radius);

  @override
  void _run(WoImage image) {
    if (radius < 1) return;
    final Uint8List p = image.pixels;
    final int w = image.width;
    final int h = image.height;
    // the colours multiplied by alpha, 255 times as fine as bytes
    final Uint16List from = Uint16List(p.length);
    final Uint16List to = Uint16List(p.length);
    for (int i = 0; i < p.length; i += 4) {
      final int alpha = p[i + 3];
      from[i] = p[i] * alpha;
      from[i + 1] = p[i + 1] * alpha;
      from[i + 2] = p[i + 2] * alpha;
      from[i + 3] = 255 * alpha;
    }
    for (int i = 0; i < 3; i++) {
      // (together the radius)
      final int part = (radius + i) ~/ 3;
      if (part == 0) continue;
      _meanOfRows(from, to, w, h, part);
      _meanOfColumns(to, from, w, h, part);
    }
    for (int i = 0; i < p.length; i += 4) {
      final int alpha = from[i + 3];
      if (alpha == 0) {
        p[i] = p[i + 1] = p[i + 2] = p[i + 3] = 0;
        continue;
      }
      final double scale = 255 / alpha;
      for (int c = i; c < i + 3; c++) {
        final int value = (from[c] * scale + 0.5).toInt();
        p[c] = value > 255 ? 255 : value;
      }
      p[i + 3] = (alpha + 127) ~/ 255;
    }
  }

  // Beyond the edges the pixels at the edge are repeated.
  static void _meanOfRows(Uint16List from, Uint16List to, int w, int h, int r) {
    final double part = 1 / (2 * r + 1);
    for (int y = 0; y < h; y++) {
      for (int first = y * w * 4; first < y * w * 4 + 4; first++) {
        final int last = first + (w - 1) * 4;
        int sum = from[first] * (r + 1);
        for (int x = 1; x <= r; x++) {
          sum += from[x < w ? first + x * 4 : last];
        }
        int before = first - r * 4;
        int next = first + (r + 1) * 4;
        for (int i = first; i <= last; i += 4, before += 4, next += 4) {
          to[i] = (sum * part + 0.5).toInt();
          sum += from[next < last ? next : last] - from[before > first ? before : first];
        }
      }
    }
  }

  // Row by row, with the sums of all columns: faster than one column after the
  // other, which jumps through the memory.
  static void _meanOfColumns(Uint16List from, Uint16List to, int w, int h, int r) {
    final double part = 1 / (2 * r + 1);
    final int row = w * 4;
    final Int32List sums = Int32List(row);
    for (int y = -r; y <= r; y++) {
      final int start = y.clamp(0, h - 1) * row;
      for (int i = 0; i < row; i++) {
        sums[i] += from[start + i];
      }
    }
    for (int y = 0; y < h; y++) {
      final int start = y * row;
      final int before = math.max(0, y - r) * row;
      final int next = math.min(h - 1, y + r + 1) * row;
      for (int i = 0; i < row; i++) {
        final int sum = sums[i];
        to[start + i] = (sum * part + 0.5).toInt();
        sums[i] = sum + from[next + i] - from[before + i];
      }
    }
  }
}

/// Squares of [size] pixels, each with the mean colour of its pixels, from the
/// top left corner of the area.
final class WoPixelateFilter extends WoImageFilter {
  /// Creates the filter; with a [size] of 1 nothing changes.
  const WoPixelateFilter(this.size);

  final int size;

  // whole squares
  @override
  WoImageRect _needed(WoImageRect part, WoImageRect area) {
    if (size < 2) return part;
    final int left = (part.left - area.left) ~/ size * size;
    final int top = (part.top - area.top) ~/ size * size;
    final int right = ((part.right - area.left + size - 1) ~/ size) * size;
    final int bottom = ((part.bottom - area.top + size - 1) ~/ size) * size;
    return WoImageRect(area.left + left, area.top + top, right - left, bottom - top).intersect(area);
  }

  @override
  void _run(WoImage image) {
    if (size < 2) return;
    final Uint8List p = image.pixels;
    for (int top = 0; top < image.height; top += size) {
      final int bottom = math.min(image.height, top + size);
      for (int left = 0; left < image.width; left += size) {
        final int right = math.min(image.width, left + size);
        int red = 0, green = 0, blue = 0, alpha = 0;
        for (int y = top; y < bottom; y++) {
          for (int i = (y * image.width + left) * 4; i < (y * image.width + right) * 4; i += 4) {
            final int a = p[i + 3];
            red += p[i] * a;
            green += p[i + 1] * a;
            blue += p[i + 2] * a;
            alpha += a;
          }
        }
        final int count = (bottom - top) * (right - left);
        int mean(int sum) => alpha == 0 ? 0 : (sum + alpha ~/ 2) ~/ alpha;
        image.fill(WoImageRect(left, top, right - left, bottom - top),
            WoColour(mean(red), mean(green), mean(blue), alpha: (alpha + count ~/ 2) ~/ count));
      }
    }
  }
}
