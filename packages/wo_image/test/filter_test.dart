// The filters: their results, and that a part is equal to the whole.

import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_image/wo_image.dart';

const WoColour _red = WoColour(255, 0, 0);
const WoColour _clear = WoColour(0, 0, 0, alpha: 0);

WoImage _noise(int width, int height) {
  final Random random = Random(1);
  final WoImage image = WoImage(width, height);
  for (int i = 0; i < image.pixels.length; i++) {
    image.pixels[i] = random.nextInt(256);
  }
  return image;
}

WoImage _after(WoImage image, WoImageFilter filter) => filter.filtered(image, image.bounds, image.bounds);

void main() {
  test('greyscale, invert and adjust', () {
    final WoImage image = WoImage(2, 1, background: const WoColour(200, 100, 50, alpha: 77));
    WoColour first(WoImageFilter filter) => _after(image, filter).pixel(0, 0);
    expect(first(const WoGrayscaleFilter()), const WoColour(124, 124, 124, alpha: 77));
    expect(first(const WoInvertFilter()), const WoColour(55, 155, 205, alpha: 77));
    expect(first(const WoAdjustFilter()), image.pixel(0, 0));
    expect(first(const WoAdjustFilter(brightness: -100)), const WoColour(0, 0, 0, alpha: 77));
    expect(first(const WoAdjustFilter(brightness: 100)), const WoColour(255, 200, 100, alpha: 77));
    expect(first(const WoAdjustFilter(contrast: -100)), const WoColour(128, 128, 128, alpha: 77));
    expect(first(const WoAdjustFilter(saturation: -100)), const WoColour(124, 124, 124, alpha: 77));
    expect(image.pixel(0, 0), const WoColour(200, 100, 50, alpha: 77), reason: 'the image is not changed');
    final WoImage noise = _noise(20, 20);
    expect(_after(noise, const WoAdjustFilter()).pixels, noise.pixels);
    for (final WoColour c in <WoColour>[WoColour.white, WoColour.black]) {
      expect(_after(WoImage(1, 1, background: c), const WoGrayscaleFilter()).pixel(0, 0), c);
    }
  });

  test('blur: an even colour stays, an edge becomes soft, clear pixels have no colour', () {
    expect(_after(WoImage(9, 5, background: _red), const WoBlurFilter(30)).pixels, WoImage(9, 5, background: _red).pixels);
    final WoImage noise = _noise(20, 20);
    expect(_after(noise, const WoBlurFilter(0)).pixels, noise.pixels);

    final WoImage edge = WoImage(40, 3)..fill(const WoImageRect(0, 0, 20, 3), WoColour.black);
    final WoImage soft = _after(edge, const WoBlurFilter(6));
    final List<int> row = <int>[for (int x = 0; x < 40; x++) soft.pixel(x, 1).red];
    expect((row[13], row[26]), (0, 255));
    for (int x = 14; x < 26; x++) {
      expect(row[x], greaterThan(row[x - 1]));
    }
    expect(row[19] + row[20], closeTo(255, 1));

    final WoImage half = WoImage(40, 3, background: _clear)..fill(const WoImageRect(0, 0, 20, 3), _red);
    final WoColour middle = _after(half, const WoBlurFilter(6)).pixel(20, 1);
    expect((middle.red, middle.green, middle.blue), (255, 0, 0));
    expect(middle.alpha, inExclusiveRange(60, 128));
  });

  test('pixelate: squares from the corner of the area, smaller ones at the end', () {
    final WoImage image = WoImage(10, 4)..fill(const WoImageRect(0, 0, 2, 4), WoColour.black);
    final WoImage result = _after(image, const WoPixelateFilter(4));
    expect((result.pixel(0, 0), result.pixel(3, 3)), (const WoColour(128, 128, 128), const WoColour(128, 128, 128)));
    expect((result.pixel(4, 0), result.pixel(9, 3)), (WoColour.white, WoColour.white));
    final WoImage half = WoImage(2, 1, background: _clear)..fill(const WoImageRect(0, 0, 1, 1), _red);
    expect(_after(half, const WoPixelateFilter(2)).pixel(1, 0), const WoColour(255, 0, 0, alpha: 128));
  });

  test('a part is equal to the same part of the whole', () {
    final WoImage image = _noise(90, 70);
    const WoImageRect area = WoImageRect(5, 3, 80, 60);
    for (final WoImageFilter filter in const <WoImageFilter>[
      WoGrayscaleFilter(),
      WoInvertFilter(),
      WoAdjustFilter(brightness: 20, contrast: 30, saturation: -40),
      WoBlurFilter(1),
      WoBlurFilter(2),
      WoBlurFilter(10),
      WoBlurFilter(200),
      WoPixelateFilter(7),
      WoPixelateFilter(100),
    ]) {
      final WoImage whole = filter.filtered(image, area, area);
      for (final WoImageRect part in const <WoImageRect>[
        WoImageRect(5, 3, 10, 10),
        WoImageRect(33, 21, 17, 9),
        WoImageRect(84, 62, 1, 1),
      ]) {
        expect(filter.filtered(image, part, area).pixels,
            whole.copyRect(WoImageRect(part.left - 5, part.top - 3, part.width, part.height)).pixels,
            reason: '${filter.runtimeType} $part');
      }
    }
  });

  test('the edit: only in the area, one step, undo and redo', () {
    final WoImage image = _noise(30, 30);
    final WoImage before = image.copyRect(image.bounds);
    final WoImageHistory history = WoImageHistory(image);
    history.apply(const WoFilterImage(WoBlurFilter(4), WoImageRect(20, 20, 50, 50)));
    final WoImage after = image.copyRect(image.bounds);
    for (int y = 0; y < 30; y++) {
      for (int x = 0; x < 30; x++) {
        if (x < 20 || y < 20) expect(image.pixel(x, y), before.pixel(x, y));
      }
    }
    expect(after.pixels, isNot(before.pixels));
    history.undo();
    expect(image.pixels, before.pixels);
    expect(history.canUndo, isFalse);
    history.redo();
    expect(image.pixels, after.pixels);
    history.undo();
    history.apply(const WoFilterImage(WoInvertFilter(), WoImageRect(40, 0, 5, 5)));
    expect(history.canUndo, isFalse, reason: 'outside the image');
  });
}
