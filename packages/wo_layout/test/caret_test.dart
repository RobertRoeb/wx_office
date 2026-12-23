import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// Pages 6000 wide with margins of 1000: 4000 twips of text; 3000 high with
// margins 500 and 420: 9 lines of Liberation Serif 10 pt (230 twips).
const String _sect = '<w:sectPr><w:pgSz w:w="6000" w:h="3000"/>'
    '<w:pgMar w:top="500" w:bottom="420" w:left="1000" w:right="1000"/></w:sectPr>';

Uint8List _docx(String body) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/document.xml', '<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

String p(String text, {String pPr = ''}) =>
    '<w:p>${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}<w:r><w:t xml:space="preserve">$text</w:t></w:r></w:p>';

WoTextMap map(String body) => WoTextMap(woLayoutDocument(WoDocument.read(_docx('$body$_sect'))).pages);

WoTextPosition at(WoTextMap m, int paragraph, int offset, {bool upstream = false}) =>
    WoTextPosition(m.paragraphs[paragraph], offset, upstream: upstream);

void main() {
  test('start, end and characters across paragraphs', () {
    final WoTextMap m = map(p('Hello world') + p('Second'));
    expect(m.paragraphs.length, 2);
    expect(m.start, at(m, 0, 0));
    expect(m.end, at(m, 1, 6));
    expect(m.nextCharacter(at(m, 0, 10)), at(m, 0, 11));
    expect(m.nextCharacter(at(m, 0, 11)), at(m, 1, 0));
    expect(m.previousCharacter(at(m, 1, 0)), at(m, 0, 11));
    expect(m.nextCharacter(m.end!), m.end);
    expect(m.previousCharacter(m.start!), m.start);
    expect(m.compare(at(m, 0, 11), at(m, 1, 0)), lessThan(0));
    expect(m.compare(at(m, 1, 2), at(m, 1, 2, upstream: true)), 0);
  });

  test('caret x follows the boxes of the layout', () {
    final WoTextMap m = map(p('Hello world'));
    final WoPlacedLine line = m.pages.first.lines.first;
    final List<WoLayoutBox> boxes = line.line.boxes;
    final WoCaretRect start = m.caretRect(at(m, 0, 0))!;
    expect((start.page, start.x), (0, 1000));
    expect(start.height, line.line.ascent + line.line.descent);
    expect(start.y, line.y + line.line.baseline - line.line.ascent);
    // after "Hello" and after the space: the box edges
    expect(m.caretRect(at(m, 0, 5))!.x, 1000 + boxes[0].x + boxes[0].width);
    expect(m.caretRect(at(m, 0, 6))!.x, 1000 + boxes[2].x);
    expect(m.caretRect(at(m, 0, 11))!.x, 1000 + boxes[2].x + boxes[2].width);
    int previous = -1;
    for (int i = 0; i <= 11; i++) {
      final int x = m.caretRect(at(m, 0, i))!.x;
      expect(x, greaterThan(previous));
      previous = x;
    }
  });

  test('centred and right aligned empty paragraphs', () {
    final WoTextMap m = map(p('') + p('', pPr: '<w:jc w:val="center"/>') + p('', pPr: '<w:jc w:val="right"/>'));
    expect(m.caretRect(at(m, 0, 0))!.x, 1000);
    expect(m.caretRect(at(m, 1, 0))!.x, 3000);
    expect(m.caretRect(at(m, 2, 0))!.x, 5000);
    expect(m.caretRect(at(m, 0, 0))!.height, greaterThan(0));
  });

  test('wrapped lines: line start and end, upstream', () {
    // 4000 twips hold about 40 characters of 10 pt
    final String text = List<String>.filled(20, 'word').join(' ');
    final WoTextMap m = map(p(text));
    final List<WoPlacedLine> lines = m.pages.first.lines;
    expect(lines.length, greaterThan(1));
    final WoLayoutBox firstOfSecond = lines[1].line.boxes.first;
    final int wrap = firstOfSecond.start;
    // downstream: the start of the second line; upstream: the end of the first
    final WoCaretRect down = m.caretRect(at(m, 0, wrap))!;
    final WoCaretRect up = m.caretRect(at(m, 0, wrap, upstream: true))!;
    expect(down.x, 1000);
    expect(down.y, greaterThan(up.y));
    expect(up.x, greaterThan(3000));
    expect(m.lineEnd(at(m, 0, 0)), at(m, 0, wrap));
    expect(m.lineEnd(at(m, 0, 0)).upstream, isTrue);
    expect(m.lineStart(at(m, 0, wrap)), at(m, 0, wrap));
    expect(m.lineStart(at(m, 0, wrap, upstream: true)), at(m, 0, 0));
    // a click right of the first line gives its end, upstream
    final WoTextPosition hit = m.positionAt(0, 5900, lines[0].y + 10)!;
    expect(hit, at(m, 0, wrap));
    expect(hit.upstream, isTrue);
    // and left of the second line its start
    final WoTextPosition left = m.positionAt(0, 100, lines[1].y + 10)!;
    expect((left.offset, left.upstream), (wrap, false));
  });

  test('line breaks end a line before the break', () {
    // "ab", line break, "cd": offsets a0 b1 \n2 c3 d4
    const String body = '<w:p><w:r><w:t>ab</w:t><w:br/><w:t>cd</w:t></w:r></w:p>';
    final WoTextMap m = map(body);
    expect(m.paragraphs.first.text, 'ab\ncd');
    expect(m.lineEnd(at(m, 0, 0)), at(m, 0, 2));
    expect(m.lineEnd(at(m, 0, 0)).upstream, isFalse);
    expect(m.lineStart(at(m, 0, 4)), at(m, 0, 3));
    expect(m.caretRect(at(m, 0, 3))!.x, 1000);
    expect(m.caretRect(at(m, 0, 3))!.y, greaterThan(m.caretRect(at(m, 0, 2))!.y));
  });

  test('up and down keep the column', () {
    final WoTextMap m = map(p('first line') + p('x') + p('third line here'));
    final int goal = m.caretRect(at(m, 0, 6))!.x;
    final WoTextPosition below = m.lineBelow(at(m, 0, 6), goal)!;
    // the short paragraph: its end is nearest
    expect(below, at(m, 1, 1));
    final WoTextPosition third = m.lineBelow(below, goal)!;
    expect(third.paragraph, m.paragraphs[2]);
    expect((m.caretRect(third)!.x - goal).abs(), lessThan(150));
    expect(m.lineBelow(third, goal), isNull);
    expect(m.lineAbove(third, goal), at(m, 1, 1));
    expect(m.lineAbove(at(m, 0, 3), goal), isNull);
  });

  test('down goes on to the next page', () {
    final String body = List<String>.generate(12, (int i) => p('line $i')).join();
    final WoTextMap m = map(body);
    expect(m.pages.length, 2);
    final WoParagraph last = m.pages.first.lines.last.paragraph;
    final WoTextPosition next = m.lineBelow(WoTextPosition(last, 0), 1000)!;
    expect(m.caretRect(next)!.page, 1);
    expect(m.lineAbove(next, 1000), WoTextPosition(last, 0));
  });

  test('words', () {
    final WoTextMap m = map(p('one, two  three'));
    // o0 n1 e2 ,3 _4 t5 w6 o7 _8 _9 t10
    expect(m.nextWordStart(at(m, 0, 0)).offset, 3);
    expect(m.nextWordStart(at(m, 0, 3)).offset, 5);
    expect(m.nextWordStart(at(m, 0, 5)).offset, 10);
    expect(m.nextWordEnd(at(m, 0, 0)).offset, 3);
    expect(m.nextWordEnd(at(m, 0, 3)).offset, 8);
    expect(m.previousWordStart(at(m, 0, 10)).offset, 5);
    expect(m.previousWordStart(at(m, 0, 5)).offset, 3);
    expect(m.previousWordStart(at(m, 0, 2)).offset, 0);
    final ({WoTextPosition start, WoTextPosition end}) word = m.wordAt(at(m, 0, 6));
    expect((word.start.offset, word.end.offset), (5, 10));
    final ({WoTextPosition start, WoTextPosition end}) last = m.wordAt(at(m, 0, 15));
    expect((last.start.offset, last.end.offset), (10, 15));
  });

  test('surrogate pairs are one character', () {
    final WoTextMap m = map(p('a\u{1F600}b'));
    expect(m.nextCharacter(at(m, 0, 1)).offset, 3);
    expect(m.previousCharacter(at(m, 0, 3)).offset, 1);
    expect(m.clamp(at(m, 0, 2)).offset, 1);
  });

  test('selection rectangles', () {
    final WoTextMap m = map(p('Hello world') + p('Second'));
    final List<WoPlacedLine> lines = m.pages.first.lines;
    expect(m.selectionRects(at(m, 0, 2), at(m, 0, 2), 0), isEmpty);
    final List<WoSelectionRect> one = m.selectionRects(at(m, 0, 2), at(m, 0, 5), 0);
    expect(one.length, 1);
    expect(one.first.x, m.caretRect(at(m, 0, 2))!.x);
    expect(one.first.x + one.first.width, m.caretRect(at(m, 0, 5))!.x);
    expect((one.first.y, one.first.height), (lines[0].y, lines[0].line.height));
    // backwards across the paragraph mark: the mark adds a little
    final List<WoSelectionRect> two = m.selectionRects(at(m, 1, 3), at(m, 0, 6), 0);
    expect(two.length, 2);
    expect(two[0].x + two[0].width, greaterThan(m.caretRect(at(m, 0, 11))!.x));
    expect(two[1].x, 1000);
    expect(two[1].x + two[1].width, m.caretRect(at(m, 1, 3))!.x);
    // an empty paragraph in the middle shows its mark
    final WoTextMap e = map(p('a') + p('') + p('b'));
    expect(e.selectionRects(at(e, 0, 0), at(e, 2, 1), 0).length, 3);
  });

  test('a click in a table cell finds the cell', () {
    const String table = '<w:tbl><w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="2000"/></w:tblGrid>'
        '<w:tr><w:tc><w:p><w:r><w:t>left</w:t></w:r></w:p></w:tc>'
        '<w:tc><w:p><w:r><w:t>right</w:t></w:r></w:p><w:p><w:r><w:t>below</w:t></w:r></w:p></w:tc></w:tr></w:tbl>';
    final WoTextMap m = map(table + p('after'));
    expect(m.paragraphs.map((WoParagraph q) => q.text).toList(), <String>['left', 'right', 'below', 'after']);
    final WoPlacedLine right = m.pages.first.lines[1];
    // below the text of the left cell, at the height of "below": still the left cell
    final WoPlacedLine below = m.pages.first.lines[2];
    expect(m.positionAt(0, 1200, below.y + 10)!.paragraph, m.paragraphs[0]);
    expect(m.positionAt(0, right.x + 10, right.y + 10)!.paragraph, m.paragraphs[1]);
    // down from the left cell goes below the table, not into the right cell
    final int goal = m.caretRect(at(m, 0, 0))!.x;
    expect(m.lineBelow(at(m, 0, 0), goal)!.paragraph, m.paragraphs[3]);
    expect(m.lineBelow(at(m, 1, 0), right.x)!.paragraph, m.paragraphs[2]);
  });

  test('the map grows with a layout job', () {
    final String body = List<String>.generate(30, (int i) => p('line $i')).join();
    final WoLayoutJob job = WoLayoutJob(WoDocument.read(_docx('$body$_sect')));
    job.step(1);
    final WoTextMap m = WoTextMap(job.pages);
    final int before = m.paragraphs.length;
    while (!job.step(1)) {}
    m.update();
    expect(before, lessThan(30));
    expect(m.paragraphs.length, 30);
    expect(m.paragraphs.map((WoParagraph q) => q.text).toSet().length, 30);
  });

  test('a click in an empty part of a table cell stays in the cell', () {
    String tc(String content) => '<w:tc><w:tcPr><w:tcW w:w="2000" w:type="dxa"/></w:tcPr>$content</w:tc>';
    final WoTextMap m = map('<w:tbl><w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="2000"/></w:tblGrid>'
        '<w:tr>${tc(p('a') + p('b') + p('c') + p('d'))}${tc(p('short'))}</w:tr>'
        '<w:tr>${tc(p('e'))}${tc(p('below'))}</w:tr></w:tbl>${p('end')}');
    // below "short", nearer to the line "below"
    final WoPlacedCell cell = m.pages.first.cells[1];
    final WoTextPosition hit = m.positionAt(0, cell.x + 1500, cell.y + cell.height - 10)!;
    expect((hit.paragraph.text, hit.offset), ('short', 5));
    expect(m.positionAt(0, cell.x + 1500, cell.y + cell.height + 10)!.paragraph.text, 'below');
  });
}
