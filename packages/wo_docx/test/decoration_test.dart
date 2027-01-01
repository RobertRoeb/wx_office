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

  test('paragraph borders, each edge from the paragraph or its style', () {
    final WoDocument d = WoDocument.read(_docx(
        '<w:p><w:pPr><w:pStyle w:val="Box"/><w:pBdr><w:top w:val="nil"/><w:left w:val="double" w:sz="12" w:space="4" w:color="FF0000"/>'
        '</w:pBdr></w:pPr></w:p><w:p><w:pPr><w:pBdr><w:top w:val="none"/></w:pBdr></w:pPr></w:p>',
        styles: '<w:style w:type="paragraph" w:styleId="Box"><w:pPr><w:pBdr><w:top w:val="single" w:sz="4"/>'
            '<w:left w:val="single" w:sz="4"/><w:bottom w:val="single" w:sz="8" w:space="1" w:color="auto"/></w:pBdr></w:pPr></w:style>'));
    final List<WoParagraphBorders?> b =
        <WoParagraphBorders?>[for (final WoParagraph p in d.paragraphs) d.formats.paragraphFormat(p).borders];
    expect(b[0], (
      top: null,
      left: (line: (style: 'double', size: 12, color: 'FF0000'), space: 4),
      bottom: (line: (style: 'single', size: 8, color: null), space: 1),
      right: null,
      between: null,
    ));
    expect(b[1], isNull);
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
      (kind: 'drawing', width: 2000, height: 1000, floating: null, picture: null, shape: null),
      (kind: 'drawing', width: 1, height: 2, floating: const WoFloating(), picture: null, shape: null),
      (kind: 'pict', width: 1440, height: 720, floating: null, picture: null, shape: null),
      (kind: 'sym', width: null, height: null, floating: null, picture: null, shape: null),
    ]);
  });

  test('places of floating objects', () {
    WoFloating? place(String object) =>
        WoDocument.read(_docx('<w:p><w:r>$object</w:r></w:p>')).paragraphs.first.runs.first.objects.single.floating;
    WoFloating anchor(String attributes, String content) =>
        place('<w:drawing><wp:anchor $attributes>$content</wp:anchor></w:drawing>')!;

    const String position = '<wp:positionH relativeFrom="page"><wp:posOffset>-635000</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="margin"><wp:align>bottom</wp:align></wp:positionV>';
    const String attributes = 'distL="114300" distR="63500" distT="6350" relativeHeight="7"';
    expect(
        anchor(attributes, '$position<wp:wrapSquare wrapText="largest" distR="127000"/>'),
        const WoFloating(
          horizontalFrom: 'page',
          x: -1000,
          verticalFrom: 'margin',
          verticalAlign: 'bottom',
          wrap: WoWrap.square,
          wrapSide: WoWrapSide.largest,
          distances: (left: 180, top: 10, right: 200, bottom: 0),
          zOrder: 7,
        ));
    // behindDoc counts only without wrapping
    expect(anchor('behindDoc="1"', '<wp:wrapNone/>').behindText, isTrue);
    expect(anchor('behindDoc="1"', '<wp:wrapTopAndBottom/>').behindText, isFalse);
    expect(anchor('', '<wp:wrapNone/>').movesWithText, isTrue);
    final WoFloating simple = anchor('simplePos="1"', '<wp:simplePos x="635" y="1270"/>$position');
    expect((simple.horizontalFrom, simple.x, simple.verticalFrom, simple.y, simple.verticalAlign), ('page', 1, 'page', 2, null));

    WoFloating shape(String style, [String content = '']) =>
        place('<w:pict><v:shape style="position:absolute;width:72pt;height:36pt;$style">$content</v:shape></w:pict>')!;
    final WoFloating vml = shape('margin-left:-10pt;margin-top:20pt;z-index:-5;mso-position-vertical-relative:page');
    expect((vml.x, vml.y, vml.verticalFrom, vml.wrap, vml.behindText, vml.zOrder), (-200, 400, 'page', WoWrap.none, true, 503316475));
    final WoFloating wrapped = shape('mso-position-horizontal:center;mso-wrap-distance-left:5pt',
        '<w10:wrap xmlns:w10="urn:schemas-microsoft-com:office:word" type="square" side="left"/>');
    expect((wrapped.horizontalAlign, wrapped.wrap, wrapped.wrapSide, wrapped.behindText),
        ('center', WoWrap.square, WoWrapSide.left, false));
    expect((wrapped.distances.left, wrapped.distances.right), (100, 180));
  });

  // A table with the style T: rows of cells that hold one paragraph "x".
  WoDocument styled(String style, {required String look, int rows = 4, String tblPr = '', String cellP = ''}) {
    final String cell = '<w:tc><w:p>$cellP<w:r><w:t>x</w:t></w:r></w:p></w:tc>';
    return WoDocument.read(_docx(
        '<w:tbl><w:tblPr><w:tblStyle w:val="T"/>$tblPr<w:tblLook w:val="$look"/></w:tblPr>'
        '<w:tblGrid><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/></w:tblGrid>'
        '${'<w:tr>${cell * 3}</w:tr>' * rows}</w:tbl><w:p/>',
        styles: '<w:style w:type="paragraph" w:styleId="B"><w:rPr><w:b/></w:rPr></w:style>'
            '<w:style w:type="table" w:styleId="T">$style</w:style>'));
  }

  String part(String type, String fill, [String rPr = '']) => '<w:tblStylePr w:type="$type"><w:rPr>$rPr</w:rPr>'
      '<w:tcPr><w:shd w:val="clear" w:fill="$fill"/></w:tcPr></w:tblStylePr>';

  List<String> shadings(WoDocument d) => <String>[
        for (final WoTableRow row in d.body.blocks.whereType<WoTable>().first.rows)
          <String>[for (final WoTableCell c in row.cells) d.formats.cellFormat(c).shading?.substring(0, 2) ?? '-'].join(' '),
      ];

  test('conditional formats of a table style, in the order of Word', () {
    final String style = '<w:tblPr><w:tblStyleRowBandSize w:val="1"/><w:tblStyleColBandSize w:val="1"/></w:tblPr>'
        '${part('firstRow', 'F00000')}${part('lastRow', 'A00000')}${part('firstCol', 'C00000')}${part('lastCol', 'D00000')}'
        '${part('band1Vert', 'E10000')}${part('band1Horz', 'B10000')}${part('band2Horz', 'B20000')}${part('nwCell', '990000')}';
    expect(shadings(styled(style, look: '01E0')), <String>['99 F0 F0', 'C0 E1 D0', 'C0 E1 D0', 'A0 A0 A0']);
    expect(shadings(styled(style, look: '0420')), <String>['F0 F0 F0', 'B1 B1 B1', 'B2 B2 B2', 'B1 B1 B1']);
    expect(shadings(styled(style, look: '0600')), <String>['- - -', '- - -', '- - -', '- - -']);
    // without a band size there are no bands
    expect(shadings(styled(part('band1Horz', 'B10000'), look: '0400')).toSet(), <String>{'- - -'});
  });

  test('text in tables takes the format of the table style', () {
    final String style = '<w:pPr><w:spacing w:after="40"/></w:pPr><w:rPr><w:sz w:val="16"/></w:rPr>'
        '${part('firstRow', 'F00000', '<w:b/>')}';
    WoDocument d = styled(style, look: '0020');
    List<WoParagraph> all = d.paragraphs.toList();
    expect(d.formats.paragraphFormat(all.first).spaceAfter, 40);
    expect(d.formats.paragraphFormat(all.last).spaceAfter, 0); // after the table
    WoRunFormat format(int i) => d.formats.runFormat(all[i], all[i].runs.first);
    expect((format(0).bold, format(0).fontSize), (true, 16));
    expect((format(3).bold, format(3).fontSize), (false, 16));
    // bold in the table style and in the paragraph style: not bold (Word)
    d = styled(style, look: '0020', cellP: '<w:pPr><w:pStyle w:val="B"/></w:pPr>');
    all = d.paragraphs.toList();
    expect((format(0).bold, format(3).bold), (false, true));
  });

  test('cell margins, indent and alignment of a table', () {
    final WoDocument d = styled('<w:tblPr><w:tblInd w:w="50" w:type="dxa"/><w:tblCellMar><w:top w:w="10" w:type="dxa"/>'
        '<w:left w:w="20" w:type="dxa"/></w:tblCellMar></w:tblPr>', look: '0000', tblPr: '<w:jc w:val="center"/>'
        '<w:tblCellMar><w:left w:w="30" w:type="dxa"/></w:tblCellMar>');
    final WoTable table = d.body.blocks.whereType<WoTable>().first;
    final WoCellFormat f = d.formats.cellFormat(table.rows.first.cells.first);
    expect((f.marginTop, f.marginLeft, f.marginBottom, f.marginRight), (10, 30, 0, 108));
    expect((d.formats.tableFormat(table).indent, d.formats.tableFormat(table).alignment), (50, 'center'));
  });

  test('rows that may not be split, header rows, borders at a page break', () {
    final WoDocument d = WoDocument.read(_docx('<w:tbl><w:tblPr><w:tblBorders><w:top w:val="single" w:sz="24"/>'
        '<w:bottom w:val="single" w:sz="16"/><w:insideH w:val="single" w:sz="4"/></w:tblBorders></w:tblPr>'
        '<w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr><w:tc><w:p/></w:tc></w:tr>'
        '<w:tr><w:trPr><w:cantSplit w:val="0"/><w:tblHeader w:val="false"/></w:trPr><w:tc><w:p/></w:tc></w:tr>'
        '<w:tr><w:tc><w:tcPr><w:tcBorders><w:bottom w:val="single" w:sz="8"/></w:tcBorders></w:tcPr><w:p/></w:tc></w:tr></w:tbl>'));
    final List<WoTableRow> rows = d.body.blocks.whereType<WoTable>().first.rows;
    expect(rows.map((WoTableRow r) => (r.cantSplit, r.isHeader)).toList(),
        <(bool, bool)>[(true, true), (false, false), (false, false)]);
    final List<WoCellFormat> f = <WoCellFormat>[for (final WoTableRow r in rows) d.formats.cellFormat(r.cells.first)];
    expect((f[1].borders.top?.size, f[1].borders.bottom?.size), (4, 4));
    expect((f[1].breakTop?.size, f[1].breakBottom?.size), (24, 16));
    // its own border goes first
    expect((f[2].breakTop?.size, f[2].breakBottom?.size), (24, 8));
  });
}
