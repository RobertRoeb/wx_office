@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_fonts/wo_fonts.dart';

// The fonts of LibreOffice on macOS; the tests are skipped without them.
const String _dir = '/Applications/LibreOffice.app/Contents/Resources/fonts/truetype';

void main() {
  final bool available = File('$_dir/Carlito-Regular.ttf').existsSync();
  final String? skip = available ? null : 'fonts of LibreOffice not installed';

  test('reads a font', () {
    final WoTrueTypeFont font = WoTrueTypeFont.parse(File('$_dir/LiberationSans-BoldItalic.ttf').readAsBytesSync());
    expect(font.familyName, 'Liberation Sans');
    expect(font.styleName, 'Bold Italic');
    expect((font.isBold, font.isItalic), (true, true));
    expect(font.unitsPerEm, 2048);
    expect(font.glyphOf(0x41), isNot(0));
    expect(font.glyphOf(0x4E00), 0);
    expect(font.characterMap.length, greaterThan(2000));
  }, skip: skip);

  test('bundled tables are up to date', () {
    for (final String name in <String>['LiberationSans-Regular', 'LiberationSerif-Italic', 'Carlito-Bold', 'Caladea-BoldItalic']) {
      final WoTrueTypeFont font = WoTrueTypeFont.parse(File('$_dir/$name.ttf').readAsBytesSync());
      final WoFontMetrics bundled = woFontMetrics(font.familyName, bold: font.isBold, italic: font.isItalic)!;
      final WoFontMetrics fresh = WoFontMetrics.decode(WoFontMetrics.encode(font));
      expect(bundled.characterCount, font.characterMap.length, reason: name);
      font.characterMap.forEach((int c, int g) {
        expect(bundled.advanceOf(c), font.advanceOf(g), reason: '$name $c');
      });
      for (final int l in 'AVTYWLPFoaeÄ.,'.runes) {
        for (final int r in 'AVTYWoaeyv.,'.runes) {
          expect(bundled.kerningOf(l, r), fresh.kerningOf(l, r), reason: '$name $l $r');
        }
      }
    }
  }, skip: skip);

  test('rejects other files', () {
    expect(() => WoTrueTypeFont.parse(Uint8List.fromList(List<int>.filled(64, 0))),
        throwsA(isA<WoFontException>()));
    expect(() => WoTrueTypeFont.parse(Uint8List(4)), throwsA(isA<WoFontException>()));
  });
}
