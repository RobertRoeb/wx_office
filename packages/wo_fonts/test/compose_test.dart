import 'package:test/test.dart';
import 'package:wo_fonts/wo_fonts.dart';

String all(String text) => woCompose(text, (_) => true);

void main() {
  test('letters and accents become one character', () {
    expect(all('Cafe\u0301 Mu\u0308nchen'), 'Café München');
    expect(all('α\u0301 ι\u0308\u0301 и\u0306'), 'ά ΐ й');
    // in any order if the accents are at different places
    expect(all('o\u0302\u0323'), 'ộ');
    expect(all('o\u0323\u0302'), 'ộ');
    // but not if they are stacked
    expect(all('e\u0301\u0302'), 'é\u0302');
    expect(all('e\u0302\u0301'), 'ế');
  });

  test('what has no character stays', () {
    expect(all('x\u0301'), 'x\u0301');
    expect(all('\u0301a'), '\u0301a');
    expect(all('plain'), 'plain');
    // only what the font has
    expect(woCompose('e\u0302\u0301', (int c) => c == 0xEA), 'ê\u0301');
    expect(woCompose('e\u0301', (_) => false), 'e\u0301');
  });

  test('widths and lengths', () {
    final WoFontMetrics carlito = woFontMetrics('Calibri')!;
    expect(carlito.widthOf('Cafe\u0301'), carlito.widthOf('Café'));
    expect(carlito.widthOf('x\u0301'), carlito.widthOf('x'));
    expect(woVisibleLength('Cafe\u0301'), 4);
  });
}
