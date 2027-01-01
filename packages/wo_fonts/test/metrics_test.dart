import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_fonts/wo_fonts.dart';

void main() {
  group('bundled metrics', () {
    test('families and styles', () {
      expect(woMetricFamilies, <String>[
        'liberation sans', 'liberation serif', 'liberation mono', 'carlito', 'caladea',
      ]);
      for (final String family in woMetricFamilies) {
        for (final bool bold in <bool>[false, true]) {
          for (final bool italic in <bool>[false, true]) {
            final WoFontMetrics m = woFontMetrics(family, bold: bold, italic: italic)!;
            expect(m.family.toLowerCase(), family);
            expect((m.bold, m.italic), (bold, italic));
          }
        }
      }
      expect(woFontMetrics('Comic Sans MS'), isNull);
    });

    test('fallback for characters no other font has', () {
      for (final bool bold in <bool>[false, true]) {
        final WoFontMetrics m = woFallbackMetrics(bold: bold);
        expect((m.family, m.bold, m.italic), ('DejaVu Sans', bold, false));
        expect('⇒∈⊂₽∀☐✓'.runes.every(m.hasCharacter), isTrue);
        expect(m.hasCharacter(0x41), isFalse); // no letters
        expect(m.hasCharacter(0x628), isFalse); // Arabic is not shaped
      }
      // so a document font of that name is not measured with it
      expect(woFontMetrics('DejaVu Sans'), isNull);
    });

    test('Microsoft fonts map to their substitutes', () {
      expect(woFontMetrics('Calibri')!.family, 'Carlito');
      expect(woFontMetrics('Cambria', bold: true)!.family, 'Caladea');
      expect(woFontMetrics('Times New Roman')!.family, 'Liberation Serif');
      expect(identical(woFontMetrics('Arial'), woFontMetrics('liberation sans')), isTrue);
    });

    test('advances match Arial and Courier New', () {
      final WoFontMetrics sans = woFontMetrics('Arial')!;
      expect(sans.unitsPerEm, 2048);
      expect(sans.advanceOf(0x41), 1366); // A
      expect(sans.advanceOf(0x20), 569); // space
      expect(sans.hasCharacter(0x4E00), isFalse);
      expect(sans.advanceOf(0x4E00), sans.unitsPerEm);
      final WoFontMetrics mono = woFontMetrics('Courier New', italic: true)!;
      for (final int c in 'iW mÄ€'.runes) {
        expect(mono.advanceOf(c), 1229);
      }
      expect(mono.kerningOf(0x41, 0x56), 0);
    });

    test('vertical metrics', () {
      final WoFontMetrics carlito = woFontMetrics('Calibri')!;
      expect((carlito.winAscent, carlito.winDescent), (1950, 550));
      expect(carlito.hheaDescender, lessThan(0));
      expect(carlito.underlinePosition, lessThan(0));
      expect(carlito.xHeight, greaterThan(0));
      expect(carlito.capHeight, greaterThan(carlito.xHeight));
    });

    test('underlines as in the Microsoft fonts', () {
      (int, int) underlineOf(String family, {bool bold = false}) {
        final WoFontMetrics m = woFontMetrics(family, bold: bold)!;
        return (m.underlinePosition, m.underlineThickness);
      }

      expect(underlineOf('Arial'), (-217, 150));
      expect(underlineOf('Arial', bold: true), (-217, 215));
      expect(underlineOf('Calibri'), (-232, 134));
      for (final String family in woMetricFamilies) {
        for (final bool bold in <bool>[false, true]) {
          // below the baseline, and its top less than a quarter of an em away
          final (int position, int thickness) = underlineOf(family, bold: bold);
          final int em = woFontMetrics(family, bold: bold)!.unitsPerEm;
          expect(position, lessThan(-em ~/ 25), reason: family);
          expect(position, greaterThan(-em ~/ 4), reason: family);
          expect(thickness, greaterThan(0), reason: family);
        }
      }
    });

    test('kerning', () {
      final WoFontMetrics sans = woFontMetrics('Arial')!;
      expect(sans.kerningOf(0x41, 0x56), -152); // AV
      expect(sans.kerningOf(0x54, 0x6F), -227); // To
      expect(sans.kerningOf(0x6F, 0x6F), 0);
      expect(sans.widthOf('AV'), 2 * 1366);
      expect(sans.widthOf('AV', kerning: true), 2 * 1366 - 152);
      // Carlito kerns by classes: many pairs, all reachable.
      final WoFontMetrics carlito = woFontMetrics('Calibri')!;
      expect(carlito.kerningOf(0x41, 0x56), lessThan(0));
      expect(carlito.kerningOf(0xC4, 0x56), carlito.kerningOf(0x41, 0x56)); // Ä like A
    });

    test('units to twips', () {
      final WoFontMetrics sans = woFontMetrics('Arial')!;
      // 'A' at 11 pt: 1366 / 2048 * 11 * 20 = 146.73 twips.
      expect(sans.unitsToTwips(1366, 22), 147);
      expect(sans.unitsToTwips(-1366, 22), -147);
      expect(sans.unitsToTwips(1024, 2), 10); // half an em at 1 pt
      expect(sans.unitsToTwips(0, 22), 0);
      // Large values stay exact (also in JavaScript).
      expect(sans.unitsToTwips(2048 * 100000, 200), 200000000); // 100000 em at 100 pt
    });
  });

  group('binary form', () {
    test('rejects other data', () {
      expect(() => WoFontMetrics.decode(Uint8List.fromList(<int>[1, 2, 3, 4])),
          throwsA(isA<WoFontException>()));
      expect(() => WoFontMetrics.decode(Uint8List.fromList(<int>[0x57, 0x4F, 0x4D, 0x31])),
          throwsA(isA<WoFontException>()));
    });
  });

  test('special spaces and hyphens without a glyph have the normal width', () {
    final WoFontMetrics carlito = woFontMetrics('Carlito')!;
    expect(carlito.advanceOf(0xA0), carlito.advanceOf(0x20));
    expect(carlito.advanceOf(0x2011), carlito.advanceOf(0x2D));
    final WoFontMetrics serif = woFontMetrics('Liberation Serif')!;
    expect(serif.advanceOf(0x2011), serif.advanceOf(0x2010));
    expect(serif.shownAs(0x4E00), 0x4E00);
  });
}
