import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _wp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';

Uint8List _docx(String body) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/document.xml', '<w:document xmlns:w="$_w" xmlns:wp="$_wp"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

WoDocumentLayout _layout(String body) => woLayoutDocument(WoDocument.read(_docx(body)));

void main() {
  test('a tab to a stop with a leader carries it', () {
    final WoDocumentLayout l = _layout('<w:p><w:pPr><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="5000"/>'
        '</w:tabs></w:pPr><w:r><w:t>a</w:t><w:tab/><w:t>9</w:t><w:tab/><w:t>b</w:t></w:r></w:p>');
    final List<WoLayoutBox> tabs =
        l.pages.first.lines.first.line.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.tab).toList();
    expect(tabs.map((WoLayoutBox b) => b.leader).toList(), <String?>['dot', null]);
    expect(tabs.first.width, greaterThan(4000));
  });

  test('inline drawings have their size, floating ones none', () {
    final WoDocumentLayout l = _layout('<w:p><w:r>'
        '<w:drawing><wp:inline><wp:extent cx="1270000" cy="1905000"/></wp:inline></w:drawing>'
        '<w:drawing><wp:anchor><wp:extent cx="1270000" cy="1905000"/></wp:anchor></w:drawing>'
        '<w:t>x</w:t></w:r></w:p>');
    final WoLayoutLine line = l.pages.first.lines.first.line;
    final List<WoLayoutBox> objects = line.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.object).toList();
    expect(objects.map((WoLayoutBox b) => (b.width, b.objectHeight)).toList(), <(int, int)>[(2000, 3000), (0, 0)]);
    expect(line.ascent, 3000);
    expect(line.height, greaterThan(3000));
  });

  test('cells take the borders of the table, their own override them', () {
    final WoDocumentLayout l = _layout('<w:tbl><w:tblPr><w:tblBorders>'
        '<w:top w:val="single" w:sz="4"/><w:left w:val="single" w:sz="4"/><w:bottom w:val="single" w:sz="4"/>'
        '<w:right w:val="single" w:sz="4"/><w:insideH w:val="dotted" w:sz="4"/><w:insideV w:val="dashed" w:sz="4"/>'
        '</w:tblBorders></w:tblPr><w:tblGrid><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/></w:tblGrid>'
        '<w:tr><w:tc><w:p/></w:tc><w:tc><w:tcPr><w:tcBorders><w:top w:val="double" w:sz="8"/></w:tcBorders></w:tcPr><w:p/></w:tc></w:tr>'
        '<w:tr><w:tc><w:p/></w:tc><w:tc><w:p/></w:tc></w:tr></w:tbl><w:p/>');
    final List<WoPlacedCell> cells = l.pages.first.cells;
    String edges(WoBorders b) => <WoBorder?>[b.top, b.left, b.bottom, b.right].map((WoBorder? e) => e?.style).join(' ');
    expect(cells.map((WoPlacedCell c) => edges(c.borders)).toList(), <String>[
      'single single dotted dashed',
      'double dashed dotted single',
      'dotted single single dashed',
      'dotted dashed single single',
    ]);
  });

  // "x" on one line is 230 twips high.
  String p([int n = 1]) => '<w:p><w:r><w:t>x</w:t></w:r></w:p>' * n;
  String tc(String content, [String pr = '']) => '<w:tc><w:tcPr>$pr</w:tcPr>$content</w:tc>';
  WoDocumentLayout table(String rows, [String pr = '']) => _layout('<w:tbl><w:tblPr>$pr</w:tblPr>'
      '<w:tblGrid><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/></w:tblGrid>$rows</w:tbl>${p()}');
  List<int> tops(WoDocumentLayout l) => <int>[for (final WoPlacedLine x in l.pages.first.lines) x.y - 1440];

  test('borders take height, the wider one between two rows', () {
    // 20 above, 60 between (the bottom of the first cell), 20 below
    const String borders = '<w:tblBorders><w:top w:val="single" w:sz="8"/><w:bottom w:val="single" w:sz="8"/>'
        '<w:insideH w:val="single" w:sz="4"/></w:tblBorders>';
    final WoDocumentLayout l = table(
        '<w:tr>${tc(p(), '<w:tcBorders><w:bottom w:val="single" w:sz="24"/></w:tcBorders>')}${tc(p())}</w:tr>'
        '<w:tr>${tc(p())}${tc(p())}</w:tr>', borders);
    expect(tops(l), <int>[20, 20, 310, 310, 560]);
    // borders are centred on the edges
    expect(l.pages.first.cells.map((WoPlacedCell c) => (c.y - 1440, c.height)).toList(),
        <(int, int)>[(10, 270), (10, 270), (280, 270), (280, 270)]);
  });

  test('vertical merge, alignment and row heights', () {
    WoDocumentLayout l = table('<w:tr>${tc(p(4), '<w:vMerge w:val="restart"/>')}${tc(p())}</w:tr>'
        '<w:tr>${tc('<w:p/>', '<w:vMerge/>')}${tc(p(), '<w:vAlign w:val="bottom"/>')}</w:tr>');
    // the second row is as high as the rest of the merged cell needs
    // (its text comes after the rows it stands beside)
    expect(tops(l), <int>[0, 0, 230, 460, 690, 690, 920]);
    expect(l.pages.first.cells.map((WoPlacedCell c) => c.height).toList(), <int>[230, 230, 690, 690]);

    l = table('<w:tr><w:trPr><w:trHeight w:val="600"/></w:trPr>${tc(p())}${tc(p(), '<w:vAlign w:val="center"/>')}</w:tr>'
        '<w:tr><w:trPr><w:trHeight w:val="300" w:hRule="exact"/></w:trPr>${tc(p(2))}${tc(p())}</w:tr>');
    expect(tops(l), <int>[0, 185, 600, 830, 600, 900]);
    expect(<bool>[for (final WoPlacedLine x in l.pages.first.lines) x.clipped], <bool>[false, false, false, true, false, false]);
  });

  test('the highest top margin of a row counts for all its cells', () {
    final WoDocumentLayout l = table(
        '<w:tr>${tc(p(), '<w:tcMar><w:top w:w="200" w:type="dxa"/></w:tcMar>')}${tc(p())}</w:tr>', '<w:jc w:val="right"/>');
    expect(tops(l), <int>[200, 200, 430]);
  });

  // ---- borders of paragraphs: sizes and rules measured with Word

  String edge(String name, {int size = 8, int space = 1, String style = 'single'}) =>
      '<w:$name w:val="$style" w:sz="$size" w:space="$space"/>';
  final String box = '${edge('top')}${edge('left', space: 4)}${edge('bottom')}${edge('right', space: 4)}';
  String bp(String borders, {String more = ''}) =>
      '<w:p><w:pPr><w:pBdr>$borders</w:pBdr>$more</w:pPr><w:r><w:t>x</w:t></w:r></w:p>';
  WoParagraphFrame frame(WoDocumentLayout l, int line) => l.pages.first.lines[line].layout.frame!;

  test('the borders of a paragraph take height', () {
    final WoDocumentLayout l = _layout('${p()}${bp(box)}${p()}');
    // 20 for the line and 20 for its distance, above and below
    expect(tops(l), <int>[0, 230, 540]);
    final WoLayoutLine line = l.pages.first.lines[1].line;
    expect((line.height, line.borderAbove, line.borderBelow), (310, 40, 40));
    // the text area is 9026 wide
    expect((frame(l, 1).left, frame(l, 1).right), (-107, l.pages.first.lines[1].layout.width + 107));
  });

  test('neighbours with the same borders and indents share a box', () {
    const String after = '<w:spacing w:after="100"/>';
    WoDocumentLayout l = _layout('${bp(box, more: after)}${bp(box, more: after)}${p()}');
    expect(tops(l), <int>[0, 370, 740]);
    expect((frame(l, 0).joinsAbove, frame(l, 0).joinsBelow, frame(l, 0).gap), (false, true, 100));
    expect((frame(l, 1).joinsAbove, frame(l, 1).joinsBelow), (true, false));
    expect((frame(l, 0).bottom, frame(l, 1).top), (null, null));

    // with a line between them
    l = _layout('${bp('$box${edge('between')}', more: after)}${bp('$box${edge('between')}', more: after)}${p()}');
    expect(tops(l), <int>[0, 390, 800]);
    expect(frame(l, 1).top, isNotNull);

    // another indent, another border, a new page or a table: boxes of their own
    for (final String second in <String>[
      bp(box, more: '<w:ind w:left="100"/>'),
      bp(edge('top')),
      '<w:tbl><w:tr>${tc(p())}</w:tr></w:tbl>${bp(box)}',
    ]) {
      l = _layout('${bp(box)}$second${p()}');
      expect((frame(l, 0).joinsBelow, frame(l, 0).bottom != null), (false, true));
    }
    // the first line further right does not matter
    l = _layout('${bp(box)}${bp(box, more: '<w:ind w:firstLine="100"/>')}');
    expect(frame(l, 0).joinsBelow, isTrue);
  });

  test('a new neighbour changes the box of a paragraph laid out before', () {
    final WoDocument d = WoDocument.read(_docx('${bp(box)}${bp(box)}'));
    WoLayoutJob run([WoLayoutJob? reuse]) {
      final WoLayoutJob job = WoLayoutJob(d, reuse: reuse);
      while (!job.step(10)) {}
      return job;
    }

    WoLayoutJob job = run();
    expect(frame(job.layout, 0).joinsBelow, isTrue);
    final WoParagraph second = d.body.paragraphs.last;
    d.apply(WoFormatParagraphs((paragraph: second, offset: 0), (paragraph: second, offset: 0),
        const WoParagraphSettings(borders: WoParagraphEdges.none)));
    job = run(job);
    expect(frame(job.layout, 0).joinsBelow, isFalse);
    expect(tops(job.layout), <int>[0, 310]);
  });

  test('a box goes on over the end of the page, its last border has to fit', () {
    // pages with space for three lines
    const String sect = '<w:sectPr><w:pgSz w:w="12000" w:h="1690"/>'
        '<w:pgMar w:top="500" w:bottom="500" w:left="1000" w:right="1000"/></w:sectPr>';
    const String loose = '<w:widowControl w:val="0"/>';
    String lines(int n, {String more = ''}) => '<w:p><w:pPr>$more</w:pPr><w:r><w:t>x</w:t>${'<w:br/><w:t>x</w:t>' * (n - 1)}</w:r></w:p>';
    List<int> counts(String body) => <int>[for (final WoPage p in _layout('$body$sect').pages) p.lines.length];
    expect(counts(lines(3, more: loose)), <int>[3]);
    expect(counts(lines(3, more: '$loose<w:pBdr>${edge('bottom')}</w:pBdr>')), <int>[2, 1]);
    final WoDocumentLayout l = _layout('${lines(4, more: '$loose<w:pBdr>$box</w:pBdr>')}$sect');
    expect(l.pages.map((WoPage p) => p.lines.length).toList(), <int>[2, 2]);
    expect(l.pages[1].lines.first.line.borderAbove, 0);
  });

  test('widths of border styles', () {
    int width(String style) => woBorderWidth((style: style, size: 12, color: null));
    expect(<int>[
      for (final String s in <String>['single', 'double', 'triple', 'thinThickSmallGap', 'thickThinLargeGap', 'thinThickThinSmallGap']) width(s),
    ], <int>[30, 90, 150, 60, 75, 90]);
  });
}
