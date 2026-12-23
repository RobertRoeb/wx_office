// Tab stops behind the end of the line (the rules are measured in Word).

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

// The text behind the tab, as (line, start, end) of a text area of 9026
// twips.
(int, int, int) place(String alignment, int position, {required int mode, String text = 'Endword', int right = 0}) {
  const WoRunFormat run = WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20);
  final WoParagraphLayout layout = woLayoutParagraph(
      runs: <WoLayoutRun>[(text: 'q\t$text', format: run)],
      format: WoParagraphFormat(
          indentRight: right,
          tabs: <WoTabStop>[(position: position, alignment: alignment, leader: 'none')]),
      markFormat: run,
      width: 9026,
      compressSpaces: mode >= 15);
  for (int i = 0; i < layout.lines.length; i++) {
    for (final WoLayoutBox b in layout.lines[i].boxes) {
      if (b.kind == WoBoxKind.text && b.text != 'q') return (i, b.x, b.x + b.width);
    }
  }
  throw StateError('no text');
}

void main() {
  test('Word 2013 and later: the text ends at the end of the line', () {
    for (final String alignment in <String>['right', 'center', 'decimal']) {
      expect(place(alignment, 9072, mode: 15).$3, 9026, reason: alignment);
      expect(place(alignment, 9072, mode: 15).$1, 0, reason: alignment);
      expect(place(alignment, 9072, mode: 15, right: 2000).$3, 7026, reason: alignment);
    }
    // a left one is on the next line
    final (int line, int start, _) = place('left', 9072, mode: 15);
    expect((line, start), (1, 0));
  });

  test('a stop in the right indent counts', () {
    expect(place('right', 8000, mode: 15, right: 2000).$3, 8000);
    expect(place('left', 7100, mode: 15, right: 2000).$2, 7100);
    expect(place('center', 8900, mode: 15, right: 2000, text: 'Endwordsthatfollow').$3, 9026);
  });

  test('before Word 2013 every stop counts', () {
    expect(place('right', 9500, mode: 14).$3, 9500);
    expect(place('left', 9500, mode: 14).$2, 9500);
  });

  test('centered text ends at the end of the line at the latest', () {
    for (final int mode in <int>[14, 15]) {
      expect(place('center', 8900, mode: mode).$3, 9026);
    }
  });
}
