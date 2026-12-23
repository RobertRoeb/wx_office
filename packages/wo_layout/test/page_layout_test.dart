import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// Without styles part the text is Times New Roman (Liberation Serif) 10 pt:
// win ascent 1825 + descent 443 + external leading 87 units (the hhea
// line gap) = 187 + 43 = 230 twips per line.
const int line = 230;

// A small page: 3000 high, margins 500 and 420, so 2080 twips of text =
// 9 lines.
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

// A paragraph of [lines] lines (separated by line breaks), named [name].
String p(String name, {int lines = 1, String pPr = ''}) {
  final String runs = <String>[for (int i = 0; i < lines; i++) '<w:t>$name$i</w:t>'].join('<w:br/>');
  return '<w:p>${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}<w:r>$runs</w:r></w:p>';
}

String ps(int count) => <String>[for (int i = 0; i < count; i++) p('x$i')].join();

WoDocumentLayout layout(String body) => woLayoutDocument(WoDocument.read(_docx('$body$_sect')));

// The first text of every line per page.
List<List<String>> pages(WoDocumentLayout l) => <List<String>>[
      for (final WoPage page in l.pages)
        <String>[
          for (final WoPlacedLine placed in page.lines)
            placed.line.boxes.isEmpty ? '' : placed.line.boxes.first.text,
        ],
    ];

void main() {
  test('lines fill the pages', () {
    final WoDocumentLayout l = layout(ps(20));
    expect(l.pages.map((WoPage page) => page.lines.length).toList(), <int>[9, 9, 2]);
    final WoPage first = l.pages.first;
    expect((first.number, first.width, first.height, first.marginTop, first.marginBottom), (1, 6000, 3000, 500, 420));
    expect(first.lines.first.y, 500);
    expect(first.lines.first.x, 1000);
    expect(first.lines.last.y, 500 + 8 * line);
    expect(l.pages[1].lines.first.y, 500);
  });

  test('widow control: no single first line at the bottom (orphan)', () {
    // 8 lines leave room for one more.
    WoDocumentLayout l = layout('${ps(8)}${p('a', lines: 3)}');
    expect(pages(l)[1], <String>['a0', 'a1', 'a2']);
    l = layout('${ps(8)}${p('a', lines: 3, pPr: '<w:widowControl w:val="0"/>')}');
    expect(pages(l)[0].last, 'a0');
    expect(pages(l)[1], <String>['a1', 'a2']);
  });

  test('widow control: no single last line at the top (widow)', () {
    // 6 lines leave room for three of four.
    final WoDocumentLayout l = layout('${ps(6)}${p('a', lines: 4)}');
    expect(pages(l)[0].sublist(6), <String>['a0', 'a1']);
    expect(pages(l)[1], <String>['a2', 'a3']);
  });

  test('keep lines together', () {
    final WoDocumentLayout l = layout('${ps(6)}${p('a', lines: 4, pPr: '<w:keepLines/>')}');
    expect(pages(l)[0], hasLength(6));
    expect(pages(l)[1], <String>['a0', 'a1', 'a2', 'a3']);
  });

  test('keep with next', () {
    // The heading fits on page 1, the two lines after it do not.
    WoDocumentLayout l = layout('${ps(7)}${p('h', pPr: '<w:keepNext/>')}${p('a', lines: 2)}');
    expect(pages(l)[1], <String>['h0', 'a0', 'a1']);
    // A chain of kept paragraphs moves together.
    l = layout('${ps(6)}${p('h', pPr: '<w:keepNext/>')}${p('k', pPr: '<w:keepNext/>')}${p('a', lines: 2)}');
    expect(pages(l)[1], <String>['h0', 'k0', 'a0', 'a1']);
    // Kept with something longer than a page: the keep is dropped.
    l = layout('${ps(3)}${p('h', pPr: '<w:keepNext/><w:keepLines/>')}${p('a', lines: 12, pPr: '<w:keepLines/>')}');
    expect(pages(l)[0].sublist(3, 5), <String>['h0', 'a0']);
  });

  test('a chain of kept paragraphs ends at a page break', () {
    const String keep = '<w:keepNext/>';
    const String br = '<w:p><w:pPr>$keep</w:pPr><w:r><w:br w:type="page"/><w:t>c</w:t></w:r></w:p>';
    for (final String next in <String>[p('c', pPr: '<w:pageBreakBefore/>$keep'), br]) {
      final WoDocumentLayout l = layout('${ps(7)}${p('h', pPr: keep)}${p('k', pPr: keep)}$next${p('a', lines: 3)}');
      expect(pages(l)[0].sublist(7, 9), <String>['h0', 'k0']);
      expect(pages(l)[1].first, startsWith('c'));
      expect(l.pages, hasLength(2));
    }
  });

  test('page breaks', () {
    WoDocumentLayout l = layout('${p('a')}${p('b', pPr: '<w:pageBreakBefore/>')}');
    expect(pages(l), <List<String>>[<String>['a0'], <String>['b0']]);
    l = layout('<w:p><w:r><w:t>a</w:t><w:br w:type="page"/><w:t>b</w:t></w:r></w:p>');
    expect(pages(l), <List<String>>[<String>['a'], <String>['b']]);
    // Page break before on the first paragraph of a page: no empty page.
    l = layout(p('a', pPr: '<w:pageBreakBefore/>'));
    expect(l.pages, hasLength(1));
  });

  test('space between paragraphs', () {
    // Word takes the larger of the space after and the space before.
    WoDocumentLayout l = layout('${p('a', pPr: '<w:spacing w:after="100"/>')}${p('b', pPr: '<w:spacing w:before="50"/>')}');
    expect(l.pages.single.lines.map((WoPlacedLine x) => x.y).toList(), <int>[500, 500 + line + 100]);
    l = layout('${p('a', pPr: '<w:spacing w:after="100"/>')}${p('b', pPr: '<w:spacing w:before="250"/>')}');
    expect(l.pages.single.lines[1].y, 500 + line + 250);
    // Contextual spacing between paragraphs of the same style.
    l = layout('${p('a', pPr: '<w:spacing w:after="100"/><w:contextualSpacing/>')}'
        '${p('b', pPr: '<w:spacing w:before="50"/><w:contextualSpacing/>')}');
    expect(l.pages.single.lines[1].y, 500 + line);
    // The space before is kept on the first page and, before Word 2013
    // (the mode of these documents), after a page break; dropped where the
    // text flowed onto a new page.
    l = layout('${p('a', pPr: '<w:spacing w:before="100"/>')}${p('b', pPr: '<w:pageBreakBefore/><w:spacing w:before="100"/>')}');
    expect(l.pages.map((WoPage page) => page.lines.first.y).toList(), <int>[600, 600]);
    // After a section break only what is more than the space after before it.
    const String section = '<w:sectPr><w:pgSz w:w="6000" w:h="3000"/>'
        '<w:pgMar w:top="500" w:bottom="500" w:left="1000" w:right="1000"/></w:sectPr>';
    for (final (int after, int y) in <(int, int)>[(0, 700), (160, 540), (300, 500)]) {
      l = layout('${p('a', pPr: '<w:spacing w:after="$after"/>$section')}${p('b', pPr: '<w:spacing w:before="200"/>')}');
      expect(l.pages[1].lines.first.y, y);
    }
    l = layout('${ps(9)}${p('a', pPr: '<w:spacing w:before="100"/>')}');
    expect(l.pages[1].lines.first.y, 500);
  });

  test('sections', () {
    // A new page with the size of the new section.
    WoDocumentLayout l = layout('<w:p><w:pPr><w:sectPr><w:pgSz w:w="4000" w:h="2000"/>'
        '<w:pgMar w:top="100" w:bottom="100" w:left="100" w:right="100"/></w:sectPr></w:pPr><w:r><w:t>a</w:t></w:r></w:p>'
        '${p('b')}');
    expect(l.pages.map((WoPage page) => (page.width, page.height, page.lines.first.x, page.lines.first.y)).toList(),
        <(int, int, int, int)>[(4000, 2000, 100, 100), (6000, 3000, 1000, 500)]);
    // Continuous: on the same page, with the new left margin.
    l = layout('<w:p><w:pPr><w:sectPr><w:pgSz w:w="6000" w:h="3000"/>'
        '<w:pgMar w:top="500" w:bottom="500" w:left="1000" w:right="1000"/></w:sectPr></w:pPr><w:r><w:t>a</w:t></w:r></w:p>'
        '${p('b')}<w:sectPr><w:type w:val="continuous"/><w:pgSz w:w="6000" w:h="3000"/>'
        '<w:pgMar w:top="500" w:bottom="500" w:left="2000" w:right="1000"/></w:sectPr>');
    expect(l.pages, hasLength(1));
    expect(l.pages.single.lines.map((WoPlacedLine x) => (x.x, x.y)).toList(),
        <(int, int)>[(1000, 500), (2000, 500 + line)]);
  });

  test('an empty paragraph with a section break does not start a page', () {
    final WoDocumentLayout l = layout('${ps(9)}<w:p><w:pPr>$_sect</w:pPr></w:p>${p('b')}');
    expect(l.pages, hasLength(2));
    expect(pages(l).last, <String>['b0']);
    expect(l.pages.first.lines.last.y, 3000 - 420 - line);
  });

  test('a section on an even page inserts an empty page', () {
    final WoDocumentLayout l = woLayoutDocument(WoDocument.read(_docx(
        '<w:p><w:pPr><w:sectPr><w:pgSz w:w="6000" w:h="3000"/></w:sectPr></w:pPr><w:r><w:t>a</w:t><w:br w:type="page"/><w:t>b</w:t></w:r></w:p>'
        '${p('c')}<w:sectPr><w:type w:val="evenPage"/><w:pgSz w:w="6000" w:h="3000"/></w:sectPr>')));
    expect(pages(l), <List<String>>[<String>['a'], <String>['b'], <String>[], <String>['c0']]);
  });

  test('tables', () {
    const String cell = '<w:tc><w:tcPr><w:tcW w:w="2000" w:type="dxa"/></w:tcPr>';
    final String row = '<w:tr>$cell${p('a')}</w:tc>$cell${p('b', lines: 2)}</w:tc></w:tr>';
    final WoDocumentLayout l = layout('${ps(6)}<w:tbl><w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="2000"/></w:tblGrid>'
        '$row$row</w:tbl>${p('c')}');
    // The first row fits on page 1 (6 + 2 lines); of the second only one
    // line does.
    final List<WoPlacedLine> first = l.pages[0].lines.sublist(6);
    expect(first.map((WoPlacedLine x) => (x.x, x.y)).toList(), <(int, int)>[
      (1000, 500 + 6 * line), (3000, 500 + 6 * line), (3000, 500 + 7 * line),
      (1000, 500 + 8 * line), (3000, 500 + 8 * line),
    ]);
    expect(l.pages[0].cells.map((WoPlacedCell c) => (c.x, c.width, c.height)).toList(), <(int, int, int)>[
      (892, 2000, 2 * line), (2892, 2000, 2 * line), (892, 2000, line), (2892, 2000, line),
    ]);
    expect(pages(l)[1], <String>['b1', 'c0']);
    expect(l.pages[1].cells.map((WoPlacedCell c) => (c.y, c.height)).toList(), <(int, int)>[(500, line), (500, line)]);
    expect(l.pages[1].lines.last.y, 500 + line);
  });

  test('describe', () {
    expect(layout('${p('a')}${p('b', pPr: '<w:pageBreakBefore/>')}').describe(),
        'page 1 6000x3000\n  500 1000 230 a0\npage 2 6000x3000\n  500 1000 230 b0\n');
  });
}
