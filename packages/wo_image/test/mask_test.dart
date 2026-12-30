// Selections of any shape: which pixels a mask has, and the edits that use it.

import 'package:test/test.dart';
import 'package:wo_image/wo_image.dart';

const WoColour _red = WoColour(255, 0, 0);
const WoColour _blue = WoColour(0, 0, 255);
const WoColour _clear = WoColour(0, 0, 0, alpha: 0);
const WoImageRect _all = WoImageRect(0, 0, 20, 20);

typedef _Points = List<({int x, int y})>;

// The mask in rows of '#' and '.'.
List<String> _rows(WoImageMask mask) => <String>[
      for (int y = mask.rect.top; y < mask.rect.bottom; y++)
        <String>[for (int x = mask.rect.left; x < mask.rect.right; x++) mask.contains(x, y) ? '#' : '.'].join(),
    ];

// 5 × 5 pixels at (2, 3)
final WoImageMask _diamond =
    WoImageMask.enclosedBy(const <({int x, int y})>[(x: 4, y: 3), (x: 6, y: 5), (x: 4, y: 7), (x: 2, y: 5)], _all)!;

void main() {
  test('what a line encloses, with the line', () {
    expect(_diamond.rect, const WoImageRect(2, 3, 5, 5));
    expect(_rows(_diamond), <String>['..#..', '.###.', '#####', '.###.', '..#..']);
    expect((_diamond.contains(1, 5), _diamond.contains(7, 5), _diamond.contains(4, 8)), (false, false, false));
    // the same as a rectangle with these corners, in both directions
    const _Points square = <({int x, int y})>[(x: 1, y: 1), (x: 4, y: 1), (x: 4, y: 3), (x: 1, y: 3)];
    for (final _Points points in <_Points>[square, square.reversed.toList()]) {
      final WoImageMask mask = WoImageMask.enclosedBy(points, _all)!;
      expect(mask.rect, WoImageRect.fromCorners(1, 1, 4, 3));
      expect(_rows(mask), <String>['####', '####', '####']);
    }
  });

  test('a hollow shape stays hollow', () {
    final WoImageMask mask = WoImageMask.enclosedBy(const <({int x, int y})>[
      (x: 0, y: 0), (x: 2, y: 0), (x: 2, y: 4), (x: 6, y: 4), (x: 6, y: 0), (x: 8, y: 0), (x: 8, y: 6), (x: 0, y: 6), //
    ], _all)!;
    expect(_rows(mask),
        <String>['###...###', '###...###', '###...###', '###...###', '#########', '#########', '#########']);
  });

  test('a line that crosses itself, or goes around twice', () {
    const _Points loop = <({int x, int y})>[(x: 0, y: 0), (x: 9, y: 0), (x: 9, y: 9), (x: 0, y: 9)];
    final WoImageMask twice = WoImageMask.enclosedBy(<({int x, int y})>[
      ...loop,
      for (final ({int x, int y}) p in loop) (x: p.x + 3, y: p.y + 3),
    ], _all)!;
    expect(twice.contains(6, 6), isTrue);
    final WoImageMask eight =
        WoImageMask.enclosedBy(const <({int x, int y})>[(x: 0, y: 0), (x: 10, y: 10), (x: 10, y: 0), (x: 0, y: 10)], _all)!;
    expect((eight.contains(1, 5), eight.contains(9, 5), eight.contains(5, 1), eight.contains(5, 9)),
        (true, true, false, false));
  });

  test('the area of a similar colour', () {
    final WoImage image = WoImage(6, 4)
      ..fill(const WoImageRect(3, 0, 1, 4), _blue)
      ..fill(const WoImageRect(0, 0, 1, 1), const WoColour(245, 255, 255));
    WoImageMask at(int x, int y, int tolerance) => WoImageMask.similarTo(image, x, y, tolerance: tolerance)!;
    expect(_rows(at(1, 1, 0)), <String>['.##', '###', '###', '###']);
    expect(_rows(at(1, 1, 9)), _rows(at(1, 1, 0)));
    expect(_rows(at(1, 1, 10)), List<String>.filled(4, '###'));
    // the difference to the pixel clicked counts, not that to the neighbour
    expect(at(0, 0, 9).rect, const WoImageRect(0, 0, 1, 1));
    expect(at(4, 2, 10).rect, const WoImageRect(4, 0, 2, 4), reason: 'not connected with the left side');
    expect(at(3, 1, 0).rect, const WoImageRect(3, 0, 1, 4));
    expect(at(1, 1, 255).rect, image.bounds);
    expect(WoImageMask.similarTo(image, 6, 0), isNull);
    expect(WoImageMask.similarTo(image, 0, -1), isNull);
  });

  test('only what is in the image counts', () {
    const _Points around = <({int x, int y})>[(x: -9, y: -9), (x: 40, y: -9), (x: 40, y: 40), (x: -9, y: 40)];
    final WoImageMask all = WoImageMask.enclosedBy(around, _all)!;
    expect((all.rect, all.contains(0, 0), all.contains(19, 19)), (_all, true, true));
    // the rectangle around the line touches the image, the shape does not
    expect(
        WoImageMask.enclosedBy(const <({int x, int y})>[(x: -30, y: 5), (x: 5, y: -30), (x: -30, y: -30)], _all), isNull);
    expect(WoImageMask.enclosedBy(const <({int x, int y})>[(x: 30, y: 30)], _all), isNull);
    expect(WoImageMask.enclosedBy(const <({int x, int y})>[], _all), isNull);
  });

  test('moved and clipped', () {
    final WoImageMask moved = _diamond.movedTo(-2, 10);
    expect((moved.hasShapeOf(_diamond), moved.rect), (true, const WoImageRect(-2, 10, 5, 5)));
    final WoImageMask part = moved.clippedTo(_all)!;
    expect(part.rect, const WoImageRect(0, 10, 3, 5));
    expect(_rows(part), <String>['#..', '##.', '###', '##.', '#..']);
    expect(identical(_diamond.clippedTo(_all), _diamond), isTrue);
    expect(_diamond.movedTo(30, 0).clippedTo(_all), isNull);
    // the corner of its rectangle is in the image, but none of its pixels
    expect(_diamond.movedTo(19, 19).clippedTo(_all), isNull);
  });

  test('clear and move only the pixels of the mask, undo and redo', () {
    final WoImage image = WoImage(20, 20, background: _red);
    final WoImageHistory history = WoImageHistory(image);
    final WoImage original = image.copyRect(image.bounds);
    final WoImage part = _diamond.copyFrom(image);
    expect((part.pixel(0, 0), part.pixel(2, 2)), (_clear, _red));

    history.apply(WoClearRect(_diamond.rect, _blue, mask: _diamond));
    expect((image.pixel(2, 3), image.pixel(4, 3), image.pixel(4, 5)), (_red, _blue, _blue));
    history.undo();
    expect(image.pixels, original.pixels);

    final WoPlaceImage move =
        WoPlaceImage(part, 10, 3, clear: _diamond.rect, clearMask: _diamond, background: _blue);
    history.apply(move);
    history.replaceLast(move.movedTo(12, 10));
    expect((image.pixel(4, 5), image.pixel(2, 3), image.pixel(14, 12)), (_blue, _red, _red));
    final WoImage after = image.copyRect(image.bounds);
    history.undo();
    expect(image.pixels, original.pixels);
    expect(history.canUndo, isFalse);
    history.redo();
    expect(image.pixels, after.pixels);
  });

  test('a filter changes only the pixels of the mask; its preview is the same', () {
    final WoImage image = WoImage(20, 20, background: _red);
    final WoFilterImage edit = WoFilterImage(const WoInvertFilter(), _diamond.rect, mask: _diamond);
    const WoImageRect part = WoImageRect(3, 4, 4, 2);
    final WoImage preview = edit.filtered(image, part);
    expect(image.pixel(4, 5), _red);
    WoImageHistory(image).apply(edit);
    expect((image.pixel(4, 5), image.pixel(2, 3)), (const WoColour(0, 255, 255), _red));
    expect(preview.pixels, image.copyRect(part).pixels);
  });

  test('the dashes of the line are short in every direction', () {
    const WoImageRect area = WoImageRect(0, 0, 100, 100);
    final WoImage outline = WoImageMask.enclosedBy(
            const <({int x, int y})>[(x: 50, y: 0), (x: 99, y: 49), (x: 50, y: 98), (x: 1, y: 49)], area)!
        .outline();
    // on each of the four sides, row by row
    for (final int side in <int>[0, 1]) {
      for (final int top in <int>[5, 55]) {
        int run = 0;
        WoColour? last;
        for (int y = top; y < top + 40; y++) {
          final Iterable<int> row = <int>[for (int x = 0; x < outline.width; x++) x]
              .where((int x) => outline.pixel(x, y).alpha != 0);
          final WoColour colour = outline.pixel(side == 0 ? row.first : row.last, y);
          run = colour == last ? run + 1 : 1;
          last = colour;
          expect(run, lessThanOrEqualTo(4));
        }
      }
    }
  });

  test('pictures of the mask for the screen', () {
    final WoImage filled = _diamond.filled(_blue);
    expect((filled.pixel(0, 0), filled.pixel(2, 2)), (_clear, _blue));
    expect(_diamond.filled(_clear).pixel(2, 2).alpha, 255);
    // (3, 4) to (6, 5): only what is in the mask, transparent pixels on the ground
    const WoImageRect part = WoImageRect(3, 4, 4, 2);
    final WoImage cut = _diamond.cutOut(WoImage(4, 2, background: _blue), part);
    expect((cut.pixel(0, 0), cut.pixel(3, 0), cut.pixel(3, 1)), (_blue, _clear, _blue));
    expect(_diamond.cutOut(WoImage(4, 2, background: _clear), part).pixel(0, 0), const WoColour(208, 208, 208));
    final WoImage outline = _diamond.outline();
    expect((outline.width, outline.height), (7, 7));
    // around the pixels, not on them
    expect((outline.pixel(3, 0).alpha, outline.pixel(3, 1).alpha, outline.pixel(3, 3).alpha, outline.pixel(0, 0).alpha),
        (255, 0, 0, 0));
  });
}
