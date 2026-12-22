import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:test/test.dart';
import 'package:wo_image/wo_image.dart';

const WoColour red = WoColour(255, 0, 0);
const WoColour blue = WoColour(0, 0, 255);

void main() {
  test('new image is filled with the background', () {
    final WoImage image = WoImage(3, 2, background: red);
    expect(image.pixels.length, 24);
    expect(image.pixel(2, 1), red);
    expect(() => WoImage(0, 5), throwsA(isA<WoImageException>()));
  });

  test('line of width 1 and 3, clipped at the border', () {
    final WoImage image = WoImage(10, 10);
    final WoImageHistory history = WoImageHistory(image);
    history.apply(const WoDrawLine(0, 0, 9, 9, colour: red));
    for (int i = 0; i < 10; i++) {
      expect(image.pixel(i, i), red);
    }
    expect(image.pixel(1, 0), WoColour.white);
    history.apply(const WoDrawLine(-5, 5, 20, 5, colour: blue, width: 3));
    expect(image.pixel(0, 4), blue);
    expect(image.pixel(9, 6), blue);
    expect(image.pixel(5, 3), WoColour.white);
    expect(image.pixel(5, 7), WoColour.white);
  });

  test('rectangle outline and fill', () {
    final WoImage image = WoImage(10, 10);
    final WoImageHistory history = WoImageHistory(image);
    history.apply(const WoDrawRectangle(7, 7, 2, 2, colour: red, width: 2, fill: blue));
    expect(image.pixel(2, 2), red);
    expect(image.pixel(3, 5), red);
    expect(image.pixel(4, 4), blue);
    expect(image.pixel(5, 5), blue);
    expect(image.pixel(6, 5), red);
    expect(image.pixel(8, 8), WoColour.white);
  });

  test('undo, redo and modified', () {
    final WoImage image = WoImage(5, 5);
    final WoImageHistory history = WoImageHistory(image);
    final List<WoImageRect> changes = <WoImageRect>[];
    history.addListener(changes.add);
    expect(history.isModified, isFalse);
    history.apply(const WoDrawRectangle(1, 1, 3, 3, fill: red));
    expect(history.isModified, isTrue);
    expect(changes.last, const WoImageRect(1, 1, 3, 3));
    history.markSaved();
    expect(history.isModified, isFalse);
    history.undo();
    expect(image.pixel(2, 2), WoColour.white);
    expect(history.isModified, isTrue);
    history.redo();
    expect(image.pixel(2, 2), red);
    expect(history.isModified, isFalse);
    history.undo();
    history.apply(const WoDrawLine(0, 0, 4, 0, colour: blue));
    expect(history.canRedo, isFalse);
    expect(history.isModified, isTrue);
    history.undo();
    expect(history.isModified, isTrue, reason: 'the saved state was redone away');
  });

  test('edit outside the image changes nothing', () {
    final WoImageHistory history = WoImageHistory(WoImage(5, 5));
    history.apply(const WoDrawLine(10, 10, 20, 20, colour: red));
    expect(history.canUndo, isFalse);
  });

  test('PNG round trip, with alpha', () {
    final WoImage image = WoImage(4, 3, background: const WoColour(10, 20, 30, alpha: 128));
    WoImageHistory(image).apply(const WoDrawLine(0, 0, 3, 2, colour: red));
    final Uint8List png = image.writePng();
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    final WoImage read = WoImage.readPng(png);
    expect(read.width, 4);
    expect(read.height, 3);
    expect(read.pixels, image.pixels);
    expect(() => WoImage.readPng(Uint8List.fromList(<int>[1, 2, 3])), throwsA(isA<WoImageException>()));
  });

  test('PNG without alpha, and with a palette, become opaque RGBA', () {
    final img.Image rgb = img.Image(width: 2, height: 1);
    rgb.setPixelRgb(1, 0, 255, 0, 0);
    final WoImage fromRgb = WoImage.readPng(img.encodePng(rgb));
    expect(fromRgb.pixel(1, 0), red);
    expect(fromRgb.pixel(0, 0), WoColour.black);
    final img.Image indexed = img.Image(width: 2, height: 1, numChannels: 3, withPalette: true, paletteFormat: img.Format.uint8);
    indexed.palette!.setRgb(0, 0, 0, 255);
    indexed.palette!.setRgb(1, 255, 0, 0);
    indexed.setPixelIndex(0, 0, 1);
    indexed.setPixelIndex(1, 0, 0);
    final WoImage fromPalette = WoImage.readPng(img.encodePng(indexed));
    expect(fromPalette.pixel(0, 0), red);
    expect(fromPalette.pixel(1, 0), blue);
  });

  test('copyRect and paste', () {
    final WoImage image = WoImage(4, 4);
    image.fill(const WoImageRect(1, 1, 2, 2), red);
    final WoImage part = image.copyRect(const WoImageRect(1, 1, 2, 2));
    expect(part.pixel(0, 0), red);
    final WoImage other = WoImage(3, 3);
    other.paste(part, 2, 2);
    expect(other.pixel(2, 2), red);
    expect(other.pixel(1, 1), WoColour.white);
  });
}
