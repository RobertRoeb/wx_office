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
}
