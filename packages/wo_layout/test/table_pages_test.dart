// Tables over pages and tables in cells, with the rules measured in Word.

import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// Pages with 2080 twips of text from 500 on: 9 lines of Liberation Serif
// 10 pt (230 twips).
const String _sect = '<w:sectPr><w:pgSz w:w="6000" w:h="3000"/>'
    '<w:pgMar w:top="500" w:bottom="420" w:left="1000" w:right="1000"/></w:sectPr>';

Uint8List _docx(String body, int mode) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" '
      'Target="settings.xml"/></Relationships>');
  add('word/settings.xml', '<w:settings xmlns:w="$_w"><w:compat><w:compatSetting w:name="compatibilityMode" '
      'w:uri="http://schemas.microsoft.com/office/word" w:val="$mode"/></w:compat></w:settings>');
  add('word/document.xml', '<w:document xmlns:w="$_w"><w:body>$body$_sect</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

WoDocumentLayout layout(String body, {int mode = 15}) => woLayoutDocument(WoDocument.read(_docx(body, mode)));

String p(String text, [String pPr = '']) => '<w:p><w:pPr>$pPr</w:pPr><w:r><w:t>$text</w:t></w:r></w:p>';

// The paragraphs name1 … name[count], or one with as many lines.
String ps(String name, int count, [String pPr = '']) =>
    <String>[for (int i = 1; i <= count; i++) p('$name$i', pPr)].join();
String long(String name, int count, [String pPr = '']) => '<w:p><w:pPr>$pPr</w:pPr><w:r>'
    '${<String>[for (int i = 1; i <= count; i++) '<w:t>$name$i</w:t>'].join('<w:br/>')}</w:r></w:p>';

String tr(List<String> cells, [String trPr = '']) => '<w:tr><w:trPr>$trPr</w:trPr>'
    '${<String>[for (final String c in cells) c.startsWith('<w:tc>') ? c : tc(c)].join()}</w:tr>';
String tc(String content, [String tcPr = '']) => '<w:tc><w:tcPr>$tcPr</w:tcPr>$content</w:tc>';

String table(String rows, {String borders = '', int width = 2000}) => '<w:tbl><w:tblPr>$borders</w:tblPr>'
    '<w:tblGrid><w:gridCol w:w="$width"/><w:gridCol w:w="$width"/></w:tblGrid>$rows</w:tbl>';

// Borders of 20 twips around the table and 10 inside.
String get borders => '<w:tblBorders>${<String>[
      for (final String e in <String>['top', 'left', 'bottom', 'right']) '<w:$e w:val="single" w:sz="8"/>',
      for (final String e in <String>['insideH', 'insideV']) '<w:$e w:val="single" w:sz="4"/>',
    ].join()}</w:tblBorders>';

const String header = '<w:tblHeader/>';
const String cantSplit = '<w:cantSplit/>';
const String keepNext = '<w:keepNext/>';

// The texts of the lines per page.
List<String> pages(WoDocumentLayout l) => <String>[
      for (final WoPage page in l.pages)
        <String>[
          for (final WoPlacedLine placed in page.lines)
            if (placed.line.boxes.isNotEmpty) placed.line.boxes.first.text,
        ].join(' '),
    ];

int yOf(WoDocumentLayout l, String text, [int page = 0]) => l.pages[page].lines
    .firstWhere((WoPlacedLine x) => x.line.boxes.isNotEmpty && x.line.boxes.first.text == text)
    .y;

void main() {
  test('a row is split between the lines of each cell', () {
    final WoDocumentLayout l = layout('${ps('x', 5)}${table(tr(<String>[ps('a', 6), p('b')]))}${p('z')}');
    expect(pages(l), <String>['x1 x2 x3 x4 x5 a1 a2 a3 a4 b', 'a5 a6 z']);
    expect(l.pages.map((WoPage page) => page.cells.map((WoPlacedCell c) => (c.y, c.height)).toList()).toList(),
        <List<(int, int)>>[
          <(int, int)>[(1650, 920), (1650, 920)],
          <(int, int)>[(500, 460), (500, 460)],
        ]);
  });

  test('the borders of the table close and open the pages', () {
    final WoDocumentLayout l = layout(table('${tr(<String>[p('a'), p('b')])}${tr(<String>[ps('c', 12), p('d')])}', borders: borders));
    // 20 + 230 + 10, seven lines and 20 below; an eighth would not fit
    expect(pages(l), <String>['a b c1 c2 c3 c4 c5 c6 c7 d', 'c8 c9 c10 c11 c12']);
    expect(yOf(l, 'c8', 1), 520);
    List<(int?, int?)> sizes(int page) =>
        l.pages[page].cells.map((WoPlacedCell c) => (c.borders.top?.size, c.borders.bottom?.size)).toList();
    expect(sizes(0), <(int?, int?)>[(8, 4), (8, 4), (4, 8), (4, 8)]);
    expect(sizes(1), <(int?, int?)>[(8, 8), (8, 8)]);
  });

  test('widow control, keep lines and keep with next in cells since Word 2013', () {
    String body(String cell) => '${ps('x', 5)}${table(tr(<String>[cell, p('b')]))}';
    expect(pages(layout(body(long('a', 5)))).last, 'a4 a5');
    expect(pages(layout(body(long('a', 5)), mode: 14)).last, 'a5');
    expect(pages(layout(body(long('a', 5, '<w:keepLines/>')))).last, 'a1 a2 a3 a4 a5 b');
    expect(pages(layout(body(long('a', 5, '<w:keepLines/>')), mode: 14)).last, 'a5');
    final String keep = '${ps('a', 3)}${p('k', keepNext)}${p('l')}';
    expect(pages(layout(body(keep))).last, 'k l');
    expect(pages(layout(body(keep), mode: 14)).last, 'l');
  });

  test('a row moves as a whole if a cell cannot start on the page', () {
    final WoDocumentLayout l = layout('${ps('x', 8)}${table(tr(<String>[ps('a', 3), long('b', 2)]))}');
    expect(pages(l).last, 'a1 a2 a3 b1 b2');
    expect(pages(layout('${ps('x', 8)}${table(tr(<String>[ps('a', 3), long('b', 2)]))}', mode: 14)).last, 'a2 a3 b2');
  });

  test('rows that may not be split and given heights', () {
    String body(String trPr, int lines) => '${ps('x', 5)}${table(tr(<String>[ps('a', lines), p('b')], trPr))}';
    expect(pages(layout(body(cantSplit, 5))).last, 'a1 a2 a3 a4 a5 b');
    // higher than a page: split on a page of its own; before Word 2013 not
    expect(pages(layout(body(cantSplit, 11))).sublist(1), <String>['a1 a2 a3 a4 a5 a6 a7 a8 a9 b', 'a10 a11']);
    expect(pages(layout(body(cantSplit, 11), mode: 14)).sublist(1), <String>['a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 b']);
    expect(pages(layout(body('<w:trHeight w:val="1200"/>', 1))).last, 'a1 b');
    expect(pages(layout(body('<w:trHeight w:val="700"/>', 5))).last, 'a5');
    expect(pages(layout(body('<w:trHeight w:val="1200" w:hRule="exact"/>', 5))).last, 'a1 a2 a3 a4 a5 b');
  });

  test('header rows are repeated', () {
    final String rows = '${tr(<String>[p('h'), p('i')], header)}${tr(<String>[ps('a', 14), p('b')])}';
    final WoDocumentLayout l = layout(table(rows));
    expect(pages(l), <String>['h i a1 a2 a3 a4 a5 a6 a7 a8 b', 'h i a9 a10 a11 a12 a13 a14']);
    expect(l.pages[1].lines.map((WoPlacedLine x) => x.repeated).toList(),
        <bool>[true, true, false, false, false, false, false, false]);
    expect(l.pages[1].cells, hasLength(4));
    // not alone at the end of a page
    expect(pages(layout('${ps('x', 8)}${table(rows)}')).first, isNot(contains('h')));
    expect(pages(layout('${ps('x', 8)}${table(rows)}', mode: 14)).first, contains('h'));
    // only from the first row on
    final String second = '${tr(<String>[p('a'), p('b')])}${tr(<String>[p('h'), p('i')], header)}${tr(<String>[ps('c', 9), p('d')])}';
    expect(pages(layout(table(second))).last, 'c8 c9');
    // not where there would be no space for the row
    final String high = '${tr(<String>[ps('h', 4), p('i')], header)}${tr(<String>[ps('a', 6), p('b')], cantSplit)}';
    expect(pages(layout(table(high))), <String>['h1 h2 h3 h4 i', 'a1 a2 a3 a4 a5 a6 b']);
  });

  test('merged cells go on on the next page', () {
    String merged(int lines, String vAlign) => <String>[
          for (int i = 1; i <= 5; i++)
            tr(<String>[
              i == 1 ? tc(ps('m', lines), '<w:vMerge w:val="restart"/><w:vAlign w:val="$vAlign"/>') : tc('<w:p/>', '<w:vMerge/>'),
              p('r$i'),
            ]),
        ].join();
    WoDocumentLayout l = layout('${ps('x', 6)}${table(merged(4, 'top'))}');
    expect(pages(l), <String>['x1 x2 x3 x4 x5 x6 r1 r2 r3 m1 m2 m3', 'r4 m4 r5']);
    expect((yOf(l, 'm1'), yOf(l, 'm4', 1), yOf(l, 'r4', 1)), (1880, 500, 500));
    // the last row is as high as the text needs, and split if necessary
    l = layout('${ps('x', 2)}${table(merged(9, 'top'))}');
    expect(pages(l), <String>['x1 x2 r1 r2 r3 r4 m1 m2 m3 m4 m5 m6 m7 r5', 'm8 m9']);
    // aligned in the part of the page
    l = layout('${ps('x', 6)}${table(merged(1, 'bottom'))}');
    expect(yOf(l, 'm1'), 500 + 8 * 230);
  });

  test('the space before a paragraph that starts a page in a cell', () {
    // of the larger space before only what the space after did not take
    String cell(int before, int after) =>
        table(tr(<String>[ps('a', 8, '<w:spacing w:before="$before" w:after="$after"/>'), p('b')]));
    WoDocumentLayout l = layout(cell(100, 40));
    expect(pages(l).last, 'a7 a8');
    expect(yOf(l, 'a7', 1), 560);
    l = layout(cell(40, 100));
    expect(yOf(l, 'a7', 1), 500);
  });

  test('rows kept with the next one', () {
    String rows(String first, String second) => <String>[
          for (int i = 1; i <= 3; i++) tr(<String>[p('a$i', i < 3 ? first : ''), p('b$i', i < 3 ? second : '')]),
        ].join();
    expect(pages(layout('${ps('x', 7)}${table(rows(keepNext, ''))}')).last, 'a1 b1 a2 b2 a3 b3');
    // only the first cell counts
    expect(pages(layout('${ps('x', 7)}${table(rows('', keepNext))}')).last, 'a3 b3');
    // a paragraph before the table, the last row with the paragraph after
    expect(pages(layout('${ps('x', 7)}${p('k', keepNext)}${table(tr(<String>[ps('a', 3), p('b')], cantSplit))}')).last,
        'k a1 a2 a3 b');
    expect(pages(layout('${ps('x', 8)}${table(tr(<String>[p('a', keepNext), p('b')]))}${p('z')}')).last, 'a b z');
  });

  test('page breaks in cells', () {
    const String before = '<w:pageBreakBefore/>';
    String row(String a, String b) => '${tr(<String>[p('r'), p('s')])}${tr(<String>[a, b])}';
    expect(pages(layout(table(row(p('a', before), p('b'))))), <String>['r s', 'a b']);
    expect(pages(layout(table(row(p('a'), p('b', before))))), <String>['r s a b']);
    final WoDocumentLayout l = layout(table(tr(<String>[
      '<w:p><w:r><w:t>a</w:t><w:br w:type="page"/><w:t>b</w:t></w:r></w:p>', p('c')])));
    expect(l.pages, hasLength(1));
    expect(l.pages.single.lines, hasLength(2));
  });

  test('nested tables', () {
    final String inner = table('${tr(<String>[p('i'), p('j')])}${tr(<String>[p('k'), p('l')])}', borders: borders, width: 500);
    WoDocumentLayout l = layout('${table(tr(<String>['${p('a')}$inner<w:p/>', p('b')]))}${p('z')}');
    // 20 + 230 + 10 + 230 + 20; the empty paragraph after it has no height
    expect((yOf(l, 'a'), yOf(l, 'i'), yOf(l, 'k'), yOf(l, 'z')), (500, 750, 990, 1240));
    expect(l.pages.single.cells.map((WoPlacedCell c) => (c.x, c.y, c.width, c.height)).toList(), <(int, int, int, int)>[
      (1000, 500, 2000, 740), (3000, 500, 2000, 740), //
      (1118, 740, 500, 245), (1618, 740, 500, 245), (1118, 985, 500, 245), (1618, 985, 500, 245),
    ]);
    // before Word 2013 the outer table starts with its text at the margin
    l = layout(table(tr(<String>['${p('a')}$inner<w:p/>', p('b')])), mode: 14);
    expect(l.pages.single.lines.take(2).map((WoPlacedLine x) => x.x).toList(), <int>[1000, 1118]);

    // split over pages, without repeating its header rows
    final String high = table(
        '${tr(<String>[p('h'), p('h')], header)}${<String>[for (int i = 1; i <= 9; i++) tr(<String>[p('i$i'), p('j$i')])].join()}',
        width: 500);
    l = layout('${p('x')}${table(tr(<String>['$high${p('n')}', p('b')]))}');
    expect(pages(l), <String>['x h h i1 j1 i2 j2 i3 j3 i4 j4 i5 j5 i6 j6 i7 j7 b', 'i8 j8 i9 j9 n']);
  });

  test('the text map: document order, copies of header rows left out', () {
    final WoTextMap m = WoTextMap(layout(table('${tr(<String>[p('h'), p('i')], header)}'
            '${tr(<String>[ps('a', 10), ps('b', 9)])}'))
        .pages);
    expect(m.paragraphs.map((WoParagraph p) => p.text).join(' '),
        'h i a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 b1 b2 b3 b4 b5 b6 b7 b8 b9');
    for (int i = 0; i < m.paragraphs.length; i++) {
      expect(m.indexOf(m.paragraphs[i]), i);
    }
    WoTextPosition at(String text, [int offset = 0]) =>
        WoTextPosition(m.paragraphs.firstWhere((WoParagraph p) => p.text == text), offset);
    expect(m.compare(at('a10'), at('b1')), lessThan(0));
    expect(m.nextCharacter(at('a10', 3)), at('b1'));
    expect(m.caretRect(at('h'))!.page, 0);
    // a click on the copy goes to the first line below it
    expect(m.positionAt(1, 1100, 510), at('a9'));
    expect(m.lineAbove(at('a9'), 1100), at('a8'));
    // a9 and a10 are selected on the second page, not the copy
    expect(m.selectionRects(at('h'), at('b1'), 1), hasLength(2));
  });

  test('any table: every line is placed once', () {
    final Random random = Random(82);
    bool chance(int n) => random.nextInt(n) == 0;
    int count = 0;
    String cell(int depth) {
      final StringBuffer out = StringBuffer();
      for (int i = random.nextInt(4); i >= 0; i--) {
        out.write(long('t${count++}_', 1 + random.nextInt(chance(8) ? 25 : 4), <String>[
          if (chance(5)) keepNext,
          if (chance(6)) '<w:keepLines/>',
          if (chance(12)) '<w:pageBreakBefore/>',
          if (chance(5)) '<w:widowControl w:val="0"/>',
          if (chance(4)) '<w:spacing w:before="${random.nextInt(300)}" w:after="${random.nextInt(chance(9) ? 3000 : 200)}"/>',
        ].join()));
      }
      return out.toString();
    }

    String any(int depth) {
      final StringBuffer rows = StringBuffer();
      final int length = 1 + random.nextInt(5);
      final int headers = chance(3) ? 1 + random.nextInt(3) : 0;
      for (int r = 0; r < length; r++) {
        String merge = '';
        if (chance(3)) merge = '<w:vMerge${chance(3) || r == 0 ? ' w:val="restart"' : ''}/>';
        final String nested = depth < 2 && chance(3) ? '${any(depth + 1)}<w:p/>' : '';
        rows.write(tr(<String>[
          tc('${cell(depth)}$nested', '$merge${chance(3) ? '<w:vAlign w:val="bottom"/>' : ''}'),
          tc(cell(depth), chance(4) ? '<w:tcMar><w:top w:w="150" w:type="dxa"/></w:tcMar>' : ''),
        ], <String>[
          if (chance(4)) cantSplit,
          if (chance(6)) '<w:trHeight w:val="${random.nextInt(3000)}"${chance(3) ? ' w:hRule="exact"' : ''}/>',
          if (r < headers) header,
        ].join()));
      }
      return table(rows.toString(), borders: chance(2) ? borders : '', width: 2000 - 600 * depth);
    }

    for (int i = 0; i < 300; i++) {
      final WoDocument document = WoDocument.read(
          _docx('${ps('x', random.nextInt(9))}${any(0)}${p('z')}', chance(2) ? 15 : 14));
      final WoDocumentLayout l = woLayoutDocument(document);
      final Map<WoParagraph, List<WoLayoutLine>> placed = <WoParagraph, List<WoLayoutLine>>{};
      final Map<WoParagraph, WoParagraphLayout> layouts = <WoParagraph, WoParagraphLayout>{};
      for (final WoPage page in l.pages) {
        expect(page.isEmpty, isFalse, reason: 'document $i');
        for (final WoPlacedLine x in page.lines) {
          if (x.repeated) continue;
          (placed[x.paragraph] ??= <WoLayoutLine>[]).add(x.line);
          layouts[x.paragraph] = x.layout;
        }
      }
      for (final MapEntry<WoParagraph, List<WoLayoutLine>> e in placed.entries) {
        expect(e.value, orderedEquals(layouts[e.key]!.lines), reason: 'document $i: ${e.key.text}');
      }
      final WoTextMap m = WoTextMap(l.pages);
      // all but those of cells that another one is merged over
      final List<WoParagraph> all = <WoParagraph>[
        for (final WoParagraph x in document.paragraphs)
          if (placed.containsKey(x)) x,
      ];
      expect(m.paragraphs, orderedEquals(all), reason: 'document $i');
    }
  });
}
