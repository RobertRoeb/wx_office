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

  // rows of the image: # red, . white, o other
  List<String> rows(WoImage image) => <String>[
        for (int y = 0; y < image.height; y++)
          <String>[
            for (int x = 0; x < image.width; x++)
              image.pixel(x, y) == red ? '#' : (image.pixel(x, y) == WoColour.white ? '.' : 'o'),
          ].join(),
      ];

  test('ellipses: outline without gaps, filled, one pixel', () {
    final WoImageHistory history = WoImageHistory(WoImage(9, 7));
    history.apply(const WoDrawEllipse(0, 0, 8, 6, colour: red));
    expect(rows(history.image),
        <String>['..#####..', '.#.....#.', '#.......#', '#.......#', '#.......#', '.#.....#.', '..#####..']);
    history.undo();
    history.apply(const WoDrawEllipse(8, 6, 0, 0, colour: red, fill: blue, width: 2));
    expect(rows(history.image)[3], '##ooooo##');
    history.undo();
    history.apply(const WoDrawEllipse(4, 4, 4, 4, colour: red));
    expect(rows(history.image)[4], '....#....');
    // an outline is closed: filling the inside leaves the corners white
    for (final (int w, int h) in <(int, int)>[(40, 7), (7, 40), (33, 32), (60, 12)]) {
      final WoImageHistory big = WoImageHistory(WoImage(w, h));
      big.apply(WoDrawEllipse(0, 0, w - 1, h - 1, colour: red));
      big.apply(WoFloodFill(w ~/ 2, h ~/ 2, colour: blue));
      expect(big.image.pixel(w ~/ 2, h ~/ 2), blue);
      expect(big.image.pixel(0, 0), WoColour.white, reason: '$w x $h');
    }
  });

  test('drawing by hand', () {
    final WoImageHistory history = WoImageHistory(WoImage(5, 4));
    history.apply(const WoDrawPath(<({int x, int y})>[(x: 0, y: 0), (x: 0, y: 2), (x: 4, y: 2), (x: 9, y: 2)], colour: red));
    expect(rows(history.image), <String>['#....', '#....', '#####', '.....']);
    history.undo();
    expect(rows(history.image).toSet(), <String>{'.....'});
    history.apply(const WoDrawPath(<({int x, int y})>[(x: 4, y: 3)], colour: red));
    expect(rows(history.image)[3], '....#');
  });

  test('filling an area', () {
    final WoImageHistory history = WoImageHistory(WoImage(6, 4));
    history.apply(const WoDrawLine(3, 0, 3, 3, colour: blue));
    history.apply(const WoFloodFill(0, 0, colour: red));
    expect(rows(history.image), List<String>.filled(4, '###o..'));
    history.undo();
    expect(rows(history.image), List<String>.filled(4, '...o..'));
    history.redo();
    expect(rows(history.image)[2], '###o..');
    // nothing to do: no step
    final int steps = history.savePoint;
    history.apply(const WoFloodFill(0, 0, colour: red));
    history.apply(const WoFloodFill(-1, 0, colour: red));
    expect(history.savePoint, steps);
    // nearly the same colour
    final WoImageHistory photo = WoImageHistory(WoImage(3, 1)
      ..fill(const WoImageRect(1, 0, 1, 1), const WoColour(250, 251, 252)));
    photo.apply(const WoFloodFill(0, 0, colour: red, tolerance: 4));
    expect(rows(photo.image), <String>['#o.']);
    photo.undo();
    photo.apply(const WoFloodFill(0, 0, colour: red, tolerance: 5));
    expect(rows(photo.image), <String>['###']);
  });

  test('cropping, undo and redo', () {
    final WoImageHistory history = WoImageHistory(WoImage(5, 4));
    history.apply(const WoDrawLine(2, 1, 2, 1, colour: red));
    history.apply(const WoCropImage(WoImageRect(2, 1, 9, 2)));
    expect(rows(history.image), <String>['#..', '...']);
    history.apply(const WoDrawLine(0, 1, 2, 1, colour: red));
    history.undo();
    history.undo();
    expect(rows(history.image), <String>['.....', '..#..', '.....', '.....']);
    history.redo();
    history.redo();
    expect(rows(history.image), <String>['#..', '###']);
    final int steps = history.savePoint;
    history.apply(const WoCropImage(WoImageRect(-1, -1, 10, 10))); // all of it
    history.apply(const WoCropImage(WoImageRect(7, 7, 2, 2))); // outside
    expect(history.savePoint, steps);
  });

  test('moving a part, one step while it is moved', () {
    final WoImageHistory history = WoImageHistory(WoImage(6, 1));
    history.apply(const WoDrawRectangle(0, 0, 1, 0, colour: red));
    history.apply(const WoDrawLine(5, 0, 5, 0, colour: blue));
    history.markSaved();
    const WoImageRect part = WoImageRect(0, 0, 2, 1);
    final WoPlaceImage move = WoPlaceImage(history.image.copyRect(part), 1, 0, clear: part);
    history.apply(move);
    expect(rows(history.image).single, '.##..o');
    history.replaceLast(move.movedTo(4, 0));
    expect(rows(history.image).single, '....##');
    history.replaceLast(move.movedTo(3, 0));
    expect(rows(history.image).single, '...##o', reason: 'what was below is there again');
    expect(history.lastEdit, isA<WoPlaceImage>());
    expect(history.isModified, isTrue);
    history.undo();
    expect((rows(history.image).single, history.isModified), ('##...o', false));
    // saved in the middle of moving
    history.redo();
    history.markSaved();
    history.replaceLast(move.movedTo(2, 0));
    expect(history.isModified, isTrue);
    history.apply(const WoClearRect(WoImageRect(3, 0, 9, 1), WoColour.white));
    expect(rows(history.image).single, '..#...');
  });

  test('a piece moved out of the image stays a step of its own', () {
    final WoImageHistory history = WoImageHistory(WoImage(4, 1));
    history.apply(const WoDrawLine(0, 0, 0, 0, colour: red));
    final WoPlaceImage pasted = WoPlaceImage(WoImage(1, 1, background: red), 2, 0);
    history.apply(pasted);
    history.replaceLast(pasted.movedTo(9, 0));
    expect((rows(history.image).single, history.savePoint), ('#...', 2));
    history.replaceLast(pasted.movedTo(3, 0));
    expect(rows(history.image).single, '#..#');
    history.replaceLast(pasted.movedTo(-5, 7));
    history.undo();
    expect(rows(history.image).single, '#...');
    history.undo();
    expect(rows(history.image).single, '....');
  });

  test('pasting: transparent parts, larger than the image', () {
    final WoImageHistory history = WoImageHistory(WoImage(2, 2));
    final WoImage pasted = WoImage(3, 1, background: red)
      ..fill(const WoImageRect(1, 0, 1, 1), const WoColour(9, 9, 9, alpha: 0))
      ..fill(const WoImageRect(0, 0, 1, 1), const WoColour(255, 0, 0, alpha: 128));
    final WoPlaceImage edit = WoPlaceImage(pasted, 0, 0, size: (width: 3, height: 1));
    history.apply(edit);
    expect((history.image.width, history.image.height), (3, 2));
    expect(history.image.pixel(0, 0), const WoColour(255, 127, 127));
    expect(rows(history.image), <String>['o.#', '...']);
    history.replaceLast(edit.movedTo(1, 1));
    expect(rows(history.image), <String>['...', '.o.']);
    history.undo();
    expect(rows(history.image), <String>['..', '..']);
    // on a transparent image
    final WoImage clear = WoImage(1, 1, background: const WoColour(0, 0, 0, alpha: 0));
    clear.blend(pasted, 0, 0);
    expect(clear.pixel(0, 0), const WoColour(255, 0, 0, alpha: 128));
  });

  test('a preview is no step', () {
    final WoImageHistory history = WoImageHistory(WoImage(4, 1));
    final List<WoImageRect> changes = <WoImageRect>[];
    history.addListener(changes.add);
    history.preview(const WoDrawLine(0, 0, 1, 0, colour: red));
    expect((rows(history.image).single, history.canUndo, history.isModified), ('##..', false, false));
    history.preview(const WoDrawLine(3, 0, 3, 0, colour: red));
    expect(rows(history.image).single, '...#');
    expect(changes.last, const WoImageRect(0, 0, 4, 1));
    history.apply(const WoDrawLine(1, 0, 1, 0, colour: red));
    expect(rows(history.image).single, '.#..');
    history.preview(const WoDrawLine(0, 0, 3, 0, colour: blue));
    history.undo();
    expect(rows(history.image).single, '....');
  });

  test('a preview drawn piece by piece', () {
    final WoImageHistory history = WoImageHistory(WoImage(4, 1));
    final List<WoImageRect> changes = <WoImageRect>[];
    history.addListener(changes.add);
    history.extendPreview(const WoDrawLine(0, 0, 1, 0, colour: red));
    history.extendPreview(const WoDrawLine(1, 0, 2, 0, colour: red));
    expect(changes.last, const WoImageRect(1, 0, 2, 1));
    expect((rows(history.image).single, history.isPreview, history.canUndo), ('###.', true, false));
    // it goes as a whole, where the pieces overlap too
    history.preview(null);
    expect((rows(history.image).single, history.isPreview), ('....', false));
    expect(changes.last, const WoImageRect(0, 0, 3, 1));
  });

  test('JPEG is white where the image is transparent', () {
    final WoImage clear = WoImage(8, 8, background: const WoColour(0, 0, 0, alpha: 0));
    expect(img.decodeJpg(clear.writeJpeg())!.getPixel(4, 4).r, greaterThan(250));
    expect(clear.hasTransparency, isTrue);
  });

  test('zoomed for the screen', () {
    final WoImage image = WoImage(2, 1)..fill(const WoImageRect(0, 0, 1, 1), red);
    expect(image.zoomedSize(300), (width: 6, height: 3));
    expect(rows(image.zoomed(const WoImageRect(0, 0, 6, 3), 300)), List<String>.filled(3, '###...'));
    expect(rows(image.zoomed(const WoImageRect(2, 1, 2, 1), 300)), <String>['#.']);
    expect(image.zoomed(const WoImageRect(0, 0, 1, 1), 50).pixel(0, 0), const WoColour(255, 127, 127));
    expect(image.hasTransparency, isFalse);
    final WoImage clear = WoImage(20, 1, background: const WoColour(0, 0, 0, alpha: 0));
    expect(clear.hasTransparency, isTrue);
    final WoImage shown = clear.zoomed(const WoImageRect(0, 0, 20, 1), 100);
    expect((shown.pixel(0, 0), shown.pixel(8, 0)), (WoColour.white, const WoColour(208, 208, 208)));
  });

  test('turned and mirrored', () {
    final WoImage image = WoImage(3, 2)..fill(const WoImageRect(0, 0, 1, 1), red)..fill(const WoImageRect(2, 1, 1, 1), blue);
    final WoImage right = image.turned(1);
    expect((right.width, right.height), (2, 3));
    expect((right.pixel(1, 0), right.pixel(0, 2)), (red, blue));
    expect(image.turned(-1).pixel(0, 2), red);
    expect(image.turned(2).pixel(2, 1), red);
    expect(image.mirrored(horizontal: true).pixel(2, 0), red);
    expect(image.mirrored(vertical: true).pixel(0, 1), red);
    for (int q = 0; q < 4; q++) {
      expect(image.mirrored(horizontal: true).turned(q).turned(-q).mirrored(horizontal: true).pixels, image.pixels);
    }
  });

  test('JPEG', () {
    final WoImage image = WoImage(16, 16, background: blue);
    final img.Image read = img.decodeJpg(image.writeJpeg())!;
    expect((read.width, read.height), (16, 16));
    expect(read.getPixel(8, 8).b, greaterThan(245));
    expect(read.getPixel(8, 8).r, lessThan(10));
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

  test('polygon: filled without its right and bottom edge, outline on the corners', () {
    final WoImage image = WoImage(20, 20);
    final WoImageHistory history = WoImageHistory(image);
    const List<({int x, int y})> square = <({int x, int y})>[(x: 5, y: 5), (x: 10, y: 5), (x: 10, y: 10), (x: 5, y: 10)];
    history.apply(const WoDrawPolygon(square, fill: WoColour.black));
    int black() => <int>[for (int i = 0; i < 400; i++) i].where((int i) => image.pixels[i * 4] == 0).length;
    expect(black(), 25);
    history.undo();
    expect(black(), 0);
    history.apply(const WoDrawPolygon(square, colour: WoColour.black));
    expect(black(), 20);
    history.undo();
    // outside the image, and with crossing sides
    history.apply(const WoDrawPolygon(<({int x, int y})>[(x: -50, y: -50), (x: 50, y: -50), (x: 50, y: 50), (x: -50, y: 50)],
        fill: WoColour.black));
    expect(black(), 400);
    history.undo();
    history.apply(const WoDrawPolygon(<({int x, int y})>[(x: 0, y: 0), (x: 20, y: 0), (x: 0, y: 20), (x: 20, y: 20)],
        fill: WoColour.black));
    expect((image.pixel(10, 2), image.pixel(2, 10), image.pixel(10, 17)), (WoColour.black, WoColour.white, WoColour.black));
  });

  test('a group is one step, also with a fill that depends on it', () {
    final WoImage image = WoImage(20, 20);
    final WoImageHistory history = WoImageHistory(image);
    history.apply(const WoEditGroup(<WoImageEdit>[
      WoDrawRectangle(5, 5, 14, 14, colour: WoColour.black),
      WoFloodFill(8, 8, colour: WoColour(255, 0, 0)),
    ]));
    expect((image.pixel(8, 8), image.pixel(1, 1)), (const WoColour(255, 0, 0), WoColour.white));
    history.undo();
    expect((image.pixel(8, 8), image.pixel(5, 5), history.canUndo), (WoColour.white, WoColour.white, false));
  });

  test('resized', () {
    final WoImage image = WoImage(40, 20)..fill(const WoImageRect(0, 0, 20, 20), WoColour.black);
    final WoImage small = image.resized(10, 5);
    expect((small.width, small.height, small.pixel(1, 1), small.pixel(8, 1)), (10, 5, WoColour.black, WoColour.white));
    expect((image.pixel(1, 1), image.pixel(39, 19)), (WoColour.black, WoColour.white));
    expect(() => image.resized(0, 5), throwsA(isA<WoImageException>()));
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

  test('drawn on white and on black', () {
    Uint8List rgba(List<int> grey) =>
        Uint8List.fromList(<int>[for (final int g in grey) ...<int>[g, g, g, 0]]);
    // nothing, black, white, half of grey 100
    final WoImage image = WoImage.fromTwoGrounds(4, 1, rgba(<int>[255, 0, 255, 178]), rgba(<int>[0, 0, 255, 50]));
    expect(image.pixels.sublist(0, 12), <int>[0, 0, 0, 0, 0, 0, 0, 255, 255, 255, 255, 255]);
    expect((image.pixels[12], image.pixels[15]), (100, 127));
    expect(() => WoImage.fromTwoGrounds(2, 1, Uint8List(8), Uint8List(4)), throwsA(isA<WoImageException>()));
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
