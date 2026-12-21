import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const WoRunFormat calibri = WoRunFormat(font: 'Calibri', fontOther: 'Calibri', fontSize: 22);

WoParagraphLayout lay(String text, int width, {String alignment = 'both', bool compress = true}) => woLayoutParagraph(
      format: WoParagraphFormat(alignment: alignment),
      runs: <WoLayoutRun>[(text: text, format: calibri)],
      markFormat: calibri,
      width: width,
      compressSpaces: compress,
    );

List<String> firstLine(WoParagraphLayout l) => <String>[
      for (final WoLayoutBox b in l.lines.first.boxes)
        if (b.kind == WoBoxKind.text) b.text,
    ];

// Word 2013 and later shrink the spaces of a justified line by at most a
// quarter to take one more word, if it overhangs by at most 0.341 of its
// width with the space before it.
void main() {
  final String text = '${List<String>.filled(24, 'nnn').join(' ')} nnnn next';
  // Natural positions on a wide line.
  final List<WoLayoutBox> boxes = lay(text, 100000, alignment: 'left').lines.single.boxes;
  final WoLayoutBox word = boxes[48];
  final WoLayoutBox space = boxes[47];
  assert(word.text == 'nnnn');
  final int end = word.x + word.width;
  int spaces = 0;
  for (final WoLayoutBox b in boxes.sublist(0, 48)) {
    if (b.kind == WoBoxKind.space) spaces += b.width;
  }
  // Here the word limit is the smaller one.
  final int limit = 341 * (word.width + space.width) ~/ 1000;
  assert(limit < spaces ~/ 4);

  test('a word that overhangs a little stays, the spaces shrink', () {
    final WoParagraphLayout l = lay(text, end - limit);
    expect(firstLine(l).last, 'nnnn');
    final WoLayoutLine line = l.lines.first;
    expect(line.contentRight, end - limit);
    final List<int> widths = <int>[
      for (final WoLayoutBox b in line.boxes)
        if (b.kind == WoBoxKind.space && b != line.boxes.last) b.width,
    ];
    expect(widths.reduce((int a, int b) => a < b ? a : b), greaterThanOrEqualTo(space.width - limit ~/ 24 - 1));
    expect(lay(text, end - limit - 1).lines.first.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.text).last.text,
        'nnn');
  });

  test('only justified, only when asked', () {
    expect(firstLine(lay(text, end - 10, alignment: 'left')).last, 'nnn');
    expect(firstLine(lay(text, end - 10, compress: false)).last, 'nnn');
  });

  test('few spaces: at most a quarter of them', () {
    const String short = 'nnnnnnnnnnnnnnnnnnnn n nnnnnnnnnnnnnnnnnnnnnnnnn next';
    final List<WoLayoutBox> b = lay(short, 100000, alignment: 'left').lines.single.boxes;
    final int e = b[4].x + b[4].width;
    final int quarter = (b[1].width + b[3].width) ~/ 4;
    expect(firstLine(lay(short, e - quarter)).last, b[4].text);
    expect(firstLine(lay(short, e - quarter - 1)).last, 'n');
  });
}
