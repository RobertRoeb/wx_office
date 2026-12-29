import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wx_dart/wx_dart.dart';

Uint8List _pixels(int width, int height, List<int> rgba) =>
    Uint8List.fromList(<int>[for (int i = 0; i < width * height; i++) ...rgba]);

Future<List<int> Function(int, int)> _read(WxBitmap bitmap) async {
  final WxImage image = (await bitmap.convertToImage())!;
  final Uint8List rgba = image.getRGBA();
  final int width = image.getWidth();
  return (int x, int y) => rgba.sublist((y * width + x) * 4, (y * width + x) * 4 + 4);
}

void main() {
  const List<int> white = <int>[255, 255, 255, 255];
  const List<int> red = <int>[200, 30, 30, 255];

  testWidgets('WxBitmap.updateRGBA replaces a rectangle, clipped to the bitmap', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final WxBitmap bitmap = WxBitmap.fromRGBA(40, 30, _pixels(40, 30, white));
      expect(await bitmap.waitUntilOk(), isTrue);
      bitmap.updateRGBA(WxRect(10, 5, 4, 3), _pixels(4, 3, red));
      bitmap.updateRGBA(WxRect(38, 28, 5, 5), _pixels(5, 5, red));
      bitmap.updateRGBA(WxRect(-3, -3, 4, 4), _pixels(4, 4, red));
      bitmap.updateRGBA(WxRect(20, 20, 2, 2), _pixels(2, 2, <int>[100, 150, 200, 128]));
      bitmap.updateRGBA(WxRect(25, 20, 2, 2), _pixels(2, 2, <int>[0, 0, 0, 0]));
      expect(bitmap.isOk(), isTrue);
      expect((bitmap.getWidth(), bitmap.getHeight()), (40, 30));
      final List<int> Function(int, int) at = await _read(bitmap);
      expect(at(10, 5), red);
      expect(at(13, 7), red);
      expect(at(14, 7), white);
      expect(at(13, 8), white);
      expect(at(39, 29), red);
      expect(at(37, 29), white);
      expect(at(0, 0), red);
      expect(at(1, 1), white);
      expect(at(25, 20)[3], 0);
      final List<int> half = at(20, 20);
      expect(half[3], 128);
      expect(half[0], closeTo(100, 1));
      expect(half[1], closeTo(150, 1));
      expect(half[2], closeTo(200, 1));
    });
  });

  testWidgets('WxBitmap.updateRGBA before the bitmap is there', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final WxBitmap bitmap = WxBitmap.fromRGBA(8, 8, _pixels(8, 8, white));
      bitmap.updateRGBA(WxRect(1, 1, 2, 2), _pixels(2, 2, red));
      final List<int> Function(int, int) at = await _read(bitmap);
      expect(at(1, 1), red);
      expect(at(3, 3), white);
    });
  });
}
