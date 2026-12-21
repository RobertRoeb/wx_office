import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _rels = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const String _wp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';

// A .docx in memory with a body and optional styles.
Uint8List _docx(String body, {String? styles}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  if (styles != null) {
    add('word/_rels/document.xml.rels',
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$_rels/styles" Target="styles.xml"/></Relationships>');
    add('word/styles.xml', '<w:styles xmlns:w="$_w">$styles</w:styles>');
  }
  add('word/document.xml',
      '<w:document xmlns:w="$_w" xmlns:wp="$_wp" xmlns:v="urn:schemas-microsoft-com:vml"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  test('run shading and underline colour', () {
    final WoDocument d = WoDocument.read(_docx('<w:p><w:r><w:rPr><w:u w:val="wave" w:color="FF0000"/>'
        '<w:shd w:val="clear" w:color="auto" w:fill="d9d9d9"/></w:rPr><w:t>a</w:t></w:r>'
        '<w:r><w:rPr><w:u w:val="single" w:color="auto"/><w:shd w:val="solid" w:color="00FF00" w:fill="auto"/></w:rPr><w:t>b</w:t></w:r>'
        '<w:r><w:t>c</w:t></w:r></w:p>'));
    final WoParagraph p = d.paragraphs.first;
    final List<WoRunFormat> f = <WoRunFormat>[for (final WoRun r in p.runs) d.formats.runFormat(p, r)];
    expect((f[0].underline, f[0].underlineColor, f[0].shading), ('wave', 'FF0000', 'D9D9D9'));
    expect((f[1].underline, f[1].underlineColor, f[1].shading), ('single', null, '00FF00'));
    expect((f[2].underline, f[2].shading), (null, null));
    expect(f[0] == f[2], isFalse);
  });

  test('paragraph shading, also from the style', () {
    final WoDocument d = WoDocument.read(_docx(
        '<w:p><w:pPr><w:pStyle w:val="Box"/></w:pPr><w:r><w:t>a</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:pStyle w:val="Box"/><w:shd w:val="clear" w:fill="FFFF00"/></w:pPr></w:p>'
        '<w:p/>',
        styles: '<w:style w:type="paragraph" w:styleId="Box"><w:pPr><w:shd w:val="clear" w:fill="E7E6E6"/></w:pPr></w:style>'));
    expect(<String?>[for (final WoParagraph p in d.paragraphs) d.formats.paragraphFormat(p).shading],
        <String?>['E7E6E6', 'FFFF00', null]);
  });

  test('table borders from the style and direct, cell borders and shading', () {
    final WoDocument d = WoDocument.read(_docx(
        '<w:tbl><w:tblPr><w:tblStyle w:val="Grid"/><w:tblBorders><w:top w:val="double" w:sz="12" w:color="FF0000"/>'
        '</w:tblBorders></w:tblPr><w:tblGrid><w:gridCol w:w="1000"/></w:tblGrid>'
        '<w:tr><w:tc><w:tcPr><w:tcBorders><w:bottom w:val="nil"/><w:end w:val="dotted" w:sz="8"/></w:tcBorders>'
        '<w:shd w:val="clear" w:color="auto" w:fill="BDD6EE"/></w:tcPr><w:p/></w:tc></w:tr></w:tbl>',
        styles: '<w:style w:type="table" w:styleId="Grid"><w:tblPr><w:tblBorders>'
            '<w:top w:val="single" w:sz="4"/><w:left w:val="single" w:sz="4"/><w:bottom w:val="single" w:sz="4"/>'
            '<w:right w:val="single" w:sz="4"/><w:insideH w:val="single" w:sz="4" w:color="auto"/>'
            '<w:insideV w:val="single" w:sz="4"/></w:tblBorders></w:tblPr></w:style>'));
    final WoTable table = d.body.blocks.whereType<WoTable>().first;
    final WoBorders t = d.formats.tableBorders(table);
    expect(t.top, (style: 'double', size: 12, color: 'FF0000'));
    expect(t.left, (style: 'single', size: 4, color: null));
    expect(t.insideH, (style: 'single', size: 4, color: null));
    final WoTableCell cell = table.rows.first.cells.first;
    expect(cell.borders.bottom?.style, 'nil');
    expect(woBorderVisible(cell.borders.bottom), isFalse);
    expect(cell.borders.right, (style: 'dotted', size: 8, color: null));
    expect(cell.borders.top, isNull);
    expect(cell.shading, 'BDD6EE');
  });

  test('objects with their sizes', () {
    final WoDocument d = WoDocument.read(_docx('<w:p><w:r>'
        '<w:drawing><wp:inline><wp:extent cx="1270000" cy="635000"/></wp:inline></w:drawing>'
        '<w:t>x</w:t>'
        '<w:drawing><wp:anchor><wp:extent cx="635" cy="1270"/></wp:anchor></w:drawing>'
        '<w:pict><v:shape style="width:72pt;height:0.5in"/></w:pict>'
        '<w:sym w:font="Wingdings" w:char="F04A"/>'
        '</w:r></w:p>'));
    final WoRun run = d.paragraphs.first.runs.first;
    expect(run.text, '\uFFFCx\uFFFC\uFFFC\uFFFC');
    expect(run.objects, <WoObject>[
      (kind: 'drawing', width: 2000, height: 1000, floating: false),
      (kind: 'drawing', width: 1, height: 2, floating: true),
      (kind: 'pict', width: 1440, height: 720, floating: false),
      (kind: 'sym', width: null, height: null, floating: false),
    ]);
  });
}
