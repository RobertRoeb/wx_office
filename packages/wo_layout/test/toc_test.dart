// Tables of contents with the page numbers of the layout.

import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:xml/xml.dart';

/// A document with [count] headings, each on a page of its own.
WoDocument doc(int count) {
  final WoDocument d = WoDocument.blank(random: Random(1));
  for (int i = count; i >= 1; i--) {
    WoParagraph p = d.apply(WoInsertText(d.paragraphs.first, 0, 'Heading $i')).caret.paragraph;
    p = d.apply(WoSetParagraphStyle((paragraph: p, offset: 0), (paragraph: p, offset: 0), 'Heading 1')).paragraphs.first;
    d.apply(WoInsertText(p, 0, '\f'));
    d.apply(WoSplitParagraph(d.paragraphs.first, 0));
  }
  return d;
}

List<String> texts(WoDocument d) =>
    <String>[for (final WoParagraph p in d.tablesOfContents.single.paragraphs) p.text];

/// Whether the numbers shown are those of the pages.
void check(WoDocument d) {
  final WoPageTextOf pageText = woPageTextOf(woLayoutDocument(d).pages);
  for (final WoTocPageNumber n in d.tablesOfContents.single.pageNumbers) {
    expect(n.text, pageText(n.heading!));
  }
}

void main() {
  test('the numbers are right also when the table itself needs pages', () {
    final WoDocument d = doc(120);
    final WoHistory history = WoHistory(d);
    final String before = d.text;
    final WoChange c = woInsertTableOfContents(history, d.paragraphs.first, 0, label: 'Table of contents', title: 'Contents');
    // three pages with the table, the first heading comes on the next one
    expect(c.caret.paragraph.text, 'Heading 1\t${woPageTextOf(woLayoutDocument(d).pages)((paragraph: d.paragraphs.firstWhere((WoParagraph p) => p.text == '\fHeading 1'), offset: 1))}');
    expect(int.parse(c.caret.paragraph.text.split('\t').last), greaterThan(3));
    check(d);
    history.undo();
    expect(d.text, before);
    history.redo();
    check(d);
  });

  test('updating all, or only the numbers', () {
    final WoDocument d = doc(3);
    final WoHistory history = WoHistory(d);
    woInsertTableOfContents(history, d.paragraphs.first, 0, label: 'x');
    expect(texts(d), <String>['Heading 1\t2', 'Heading 2\t3', 'Heading 3\t4', '']);
    final WoParagraph second = d.paragraphs.firstWhere((WoParagraph p) => p.text == '\fHeading 2');
    history.apply(WoInsertText(second, 0, '\f'));
    final WoParagraph third = d.paragraphs.lastWhere((WoParagraph p) => p.text == '\fHeading 3');
    history.apply(WoInsertText(third, 1, 'New '));
    final WoTextPoint caret = (paragraph: d.paragraphs.last, offset: 1);
    WoChange? c = woUpdateTablesOfContents(history, d.tablesOfContents,
        label: 'x', numbersOnly: true, selection: (anchor: caret, caret: caret));
    expect(texts(d), <String>['Heading 1\t2', 'Heading 2\t4', 'Heading 3\t5', '']);
    expect(c!.caret, caret);
    c = woUpdateTablesOfContents(history, d.tablesOfContents, label: 'x');
    expect(texts(d), <String>['Heading 1\t2', 'Heading 2\t4', 'New Heading 3\t5', '']);
    expect(c!.caret.paragraph.text, 'Heading 1\t2');
    // nothing to do: no step to undo
    final int version = history.version;
    expect(woUpdateTablesOfContents(history, d.tablesOfContents, label: 'x', numbersOnly: true), isNull);
    expect(history.version, version);
    while (history.canUndo) {
      history.undo();
    }
    expect(d.tablesOfContents, isEmpty);
  });

  test('numbers in the format of the section', () {
    final WoDocument d = doc(1);
    final WoHistory history = WoHistory(d);
    final XmlElement section = d.package
        .xmlOf(d.mainPart)
        .descendants
        .whereType<XmlElement>()
        .firstWhere((XmlElement e) => e.name.local == 'sectPr');
    section.children.add(XmlDocument.parse('<w:pgNumType xmlns:w="$woNsW" w:fmt="lowerRoman" w:start="4"/>').rootElement.copy());
    woInsertTableOfContents(history, d.paragraphs.first, 0, label: 'x');
    expect(texts(d).first, 'Heading 1\tv');
  });

  test('the page number stands at the right edge behind dots', () {
    final WoDocument d = doc(1);
    woInsertTableOfContents(WoHistory(d), d.paragraphs.first, 0, label: 'x');
    final WoLayoutLine line = woLayoutDocument(d).pages.first.lines.first.line;
    expect(line.boxes.where((WoLayoutBox b) => b.leader != null && b.leader != 'none'), hasLength(1));
    expect(line.contentRight, 9016);
  });
}
