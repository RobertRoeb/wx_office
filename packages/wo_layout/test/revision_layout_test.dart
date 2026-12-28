import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

WoDocument _doc(String body) {
  final WoDocxPackage package = WoDocument.blank(bare: true).package;
  package.setBytes(
      'word/document.xml',
      utf8.encode('<w:document xmlns:w="$_w"><w:body>$body<w:sectPr><w:pgSz w:w="6000" w:h="8000"/>'
          '<w:pgMar w:top="500" w:bottom="500" w:left="1000" w:right="1000"/></w:sectPr></w:body></w:document>'));
  return WoDocument.fromPackage(package);
}

String _r(String text) => '<w:r><w:t xml:space="preserve">$text</w:t></w:r>';
String _ins(String text, {String author = 'Ann'}) => '<w:ins w:id="1" w:author="$author">${_r(text)}</w:ins>';
String _del(String text, {String author = 'Ann'}) =>
    '<w:del w:id="2" w:author="$author"><w:r><w:delText xml:space="preserve">$text</w:delText></w:r></w:del>';

String _text(WoLayoutLine line) =>
    line.boxes.map((WoLayoutBox b) => b.kind == WoBoxKind.space ? ' ' : b.text).join();

List<WoPage> _pages(WoDocument d, {bool show = true}) => woLayoutDocument(d, showRevisions: show).pages;

void main() {
  test('deleted text is shown without a place in the text', () {
    final WoDocument d = _doc('<w:p>${_r('one ')}${_del('two ')}${_ins('three', author: 'Bob')}</w:p><w:p>${_r('x')}</w:p>');
    final WoLayoutLine line = _pages(d).single.lines.first.line;
    expect(_text(line), 'one two three');
    expect(line.boxes.map((WoLayoutBox b) => (b.start, b.length)).toList(),
        <(int, int)>[(0, 3), (3, 1), (4, 0), (4, 0), (4, 5)]);
    final WoLayoutBox two = line.boxes[2];
    final WoLayoutBox three = line.boxes[4];
    expect((two.isDeleted, two.format.strike, two.format.underline), (true, true, null));
    expect((three.isDeleted, three.format.strike, three.format.underline), (false, false, 'single'));
    expect(two.format.color, isNot(three.format.color));
    expect(line.isChanged, isTrue);
    expect(_pages(d).single.lines[1].line.isChanged, isFalse);
    // hidden: as if accepted
    final WoLayoutLine plain = _pages(d, show: false).single.lines.first.line;
    expect(_text(plain), 'one three');
    expect((plain.isChanged, plain.boxes.last.format.color), (false, null));
  });

  test('the caret goes over deleted text', () {
    final WoTextMap map = WoTextMap(_pages(_doc('<w:p>${_r('ab')}${_del('cdefgh')}${_r('ij')}</w:p>')));
    final WoParagraph p = map.paragraphs.single;
    final List<int> x = <int>[for (int i = 0; i <= 4; i++) map.caretRect(WoTextPosition(p, i))!.x];
    expect(x, <int>[...x]..sort());
    expect(x[3] - x[2], greaterThan(x[1] - x[0]));
    // a click into the deletion goes to its place
    expect(map.positionAt(0, (x[2] + x[3]) ~/ 2, 600)!.offset, 2);
    expect(map.end!.offset, 4);
  });

  test('up and down over lines with deleted text only', () {
    final String long = List<String>.filled(60, 'gone').join(' ');
    final WoDocument d = _doc('<w:p>${_r('first ')}${_del('$long ')}${_r('last')}</w:p><w:p>${_r('end')}</w:p>');
    final WoTextMap map = WoTextMap(_pages(d));
    expect(map.pages.first.lines.length, greaterThan(4));
    final WoTextPosition down = map.lineBelow(map.start!, 1000)!;
    expect((down.paragraph, down.offset), (map.paragraphs.first, 6));
    expect(map.lineBelow(down, 1000)!.paragraph, map.paragraphs.last);
    expect(map.lineAbove(down, 1000), WoTextPosition(map.paragraphs.first, 0));
    // a word longer than the line
    final WoDocument wide = _doc('<w:p>${_r('a')}${_del('w' * 200)}${_r('b')}</w:p>');
    final WoTextMap m = WoTextMap(_pages(wide));
    expect(<int>[for (final WoPlacedLine l in m.pages.first.lines) for (final WoLayoutBox b in l.line.boxes) b.length]
        .reduce((int a, int b) => a + b), 2);
    expect(m.end!.offset, 2);
  });

  test('paragraph marks and breaks', () {
    final WoDocument d = _doc('<w:p><w:pPr><w:rPr><w:del w:id="1" w:author="Ann"/></w:rPr></w:pPr>${_r('a')}'
        '<w:del w:id="2" w:author="Ann"><w:r><w:br/><w:br w:type="page"/></w:r></w:del>${_r('b')}</w:p>'
        '<w:p><w:pPr><w:rPr><w:ins w:id="1" w:author="Ann"/></w:rPr></w:pPr></w:p>');
    final List<WoPage> pages = _pages(d);
    expect(pages.length, 1);
    final List<WoPlacedLine> lines = pages.single.lines;
    expect(lines.length, 2);
    expect(lines[0].line.trackedMark!.format.strike, isTrue);
    expect(lines[0].line.trackedMark!.x, lines[0].line.contentRight);
    expect(lines[1].line.trackedMark!.format.underline, 'single');
    expect(lines[1].line.boxes, isEmpty);
    expect(_pages(d, show: false).single.lines.first.line.trackedMark, isNull);
  });

  test('a job takes over layouts only with the same setting', () {
    final WoDocument d = _doc('<w:p>${_r('a')}${_del('b')}</w:p>');
    WoLayoutJob job(WoLayoutJob? reuse, bool show) {
      final WoLayoutJob j = WoLayoutJob(d, reuse: reuse, showRevisions: show);
      while (!j.step(100)) {}
      return j;
    }

    final WoLayoutJob shown = job(null, true);
    expect(_text(shown.pages.first.lines.first.line), 'ab');
    expect(_text(job(shown, false).pages.first.lines.first.line), 'a');
    expect(identical(job(shown, true).pages.first.lines.first.layout, shown.pages.first.lines.first.layout), isTrue);
  });

  test('documents without changes look the same', () {
    for (final FileSystemEntity f in Directory('../../test/corpus').listSync()) {
      if (f is! File || !f.path.endsWith('.docx')) continue;
      final WoDocument d = WoDocument.read(f.readAsBytesSync());
      final WoDocumentLayout shown = woLayoutDocument(d, showRevisions: true);
      if (shown.pages.any((WoPage p) => p.lines.any((WoPlacedLine l) => l.line.isChanged))) continue;
      expect(shown.describe(boxes: true) == woLayoutDocument(d).describe(boxes: true), isTrue, reason: f.path);
    }
  });
}
