import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// A .docx built in memory with the given body, so that these tests also run
// in the browser.
Uint8List _docx(String body) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" '
      'Target="https://example.com/" TargetMode="External"/></Relationships>');
  add('word/document.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="$_w" xmlns:w14="$woNsW14" xmlns:r="$woNsR"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

// The XML of the main part after saving.
String _savedXml(WoDocument document) =>
    utf8.decode(WoDocxPackage.read(document.save()).bytesOf('word/document.xml')!);

void main() {
  group('reading', () {
    test('blocks, sections, text', () {
      final WoDocument doc = WoDocument.read(_docx(
          '<w:p w14:paraId="0A0B0C0D"><w:pPr><w:pStyle w:val="Heading1"/><w:sectPr><w:pgSz w:w="100" w:h="200"/></w:sectPr></w:pPr>'
          '<w:r><w:t>Title</w:t></w:r></w:p>'
          '<w:bookmarkStart w:id="1" w:name="x"/>'
          '<w:tbl><w:tblGrid><w:gridCol w:w="500"/><w:gridCol w:w="700"/></w:tblGrid>'
          '<w:tr><w:tc><w:tcPr><w:gridSpan w:val="2"/></w:tcPr><w:p><w:r><w:t>A</w:t></w:r></w:p></w:tc></w:tr>'
          '<w:tr><w:tc><w:tcPr><w:vMerge w:val="restart"/></w:tcPr><w:p><w:r><w:t>B</w:t></w:r></w:p></w:tc>'
          '<w:tc><w:p><w:r><w:t>C</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
          '<w:p><w:r><w:t xml:space="preserve">a </w:t><w:tab/><w:t>b</w:t><w:br/><w:t>c</w:t><w:br w:type="page"/></w:r>'
          '<w:hyperlink r:id="rId7"><w:r><w:t>link</w:t></w:r></w:hyperlink>'
          '<w:del><w:r><w:delText>gone</w:delText></w:r></w:del>'
          '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText>PAGE</w:instrText></w:r>'
          '<w:r><w:drawing/></w:r></w:p>'
          '<w:sectPr><w:pgSz w:w="11906" w:h="16838" w:orient="portrait"/><w:pgMar w:top="1440" w:left="1000"/></w:sectPr>'));
      final List<WoBlock> blocks = doc.body.blocks;
      expect(blocks.map((WoBlock b) => b.runtimeType),
          <Type>[WoParagraph, WoOtherBlock, WoTable, WoParagraph]);
      expect((blocks[1] as WoOtherBlock).elementName, 'w:bookmarkStart');
      final WoParagraph title = blocks[0] as WoParagraph;
      expect(title.paraId, '0A0B0C0D');
      expect(title.properties.styleId, 'Heading1');
      expect(title.properties.endsSection, isTrue);

      final List<WoSection> sections = doc.sections;
      expect(sections, hasLength(2));
      expect(sections[0].blocks, <WoBlock>[title]);
      expect(sections[0].properties.pageWidth, 100);
      expect(sections[1].blocks, hasLength(3));
      expect(sections[1].properties.pageHeight, 16838);
      expect(sections[1].properties.marginLeft, 1000);
      expect(sections[1].properties.marginRight, isNull);

      final WoTable table = blocks[2] as WoTable;
      expect(table.gridColumns, <int>[500, 700]);
      expect(table.rows[0].cells.single.gridSpan, 2);
      expect(table.rows[1].cells[0].verticalMerge, 'restart');
      expect(table.rows[1].cells[1].verticalMerge, isNull);

      final WoParagraph last = blocks[3] as WoParagraph;
      expect(last.text, 'a \tb\nc\flink$woObjectCharacter');
      expect(last.inlines.whereType<WoHyperlink>().single.url, 'https://example.com/');
      expect(doc.paragraphs.map((WoParagraph p) => p.text), <String>['Title', 'A', 'B', 'C', last.text]);
      expect(doc.isModified, isFalse);
    });

    test('properties and toggles', () {
      final WoDocument doc = WoDocument.read(_docx(
          '<w:p><w:pPr><w:numPr><w:ilvl w:val="1"/><w:numId w:val="3"/></w:numPr><w:ind w:left="720" w:hanging="360"/>'
          '<w:spacing w:before="120" w:line="360" w:lineRule="auto"/><w:jc w:val="both"/></w:pPr>'
          '<w:r><w:rPr><w:b/><w:i w:val="0"/><w:strike w:val="true"/><w:u w:val="single"/><w:sz w:val="28"/>'
          '<w:rFonts w:ascii="Arial"/><w:color w:val="FF0000"/></w:rPr><w:t>x</w:t></w:r><w:r><w:t>y</w:t></w:r></w:p>'));
      final WoParagraph p = doc.paragraphs.single;
      expect(p.properties.numbering, (numId: 3, level: 1));
      expect(p.properties.indentLeft, 720);
      expect(p.properties.indentFirstLine, -360);
      expect(p.properties.spaceBefore, 120);
      expect(p.properties.spaceAfter, isNull);
      expect(p.properties.lineSpacing, 360);
      expect(p.properties.lineRule, 'auto');
      expect(p.properties.alignment, 'both');
      final WoRunProperties r = p.runs[0].properties;
      expect(r.bold, isTrue);
      expect(r.italic, isFalse);
      expect(r.strike, isTrue);
      expect(r.underline, 'single');
      expect(r.fontSize, 28);
      expect(r.font, 'Arial');
      expect(r.color, 'FF0000');
      expect(p.runs[1].properties.bold, isNull);
    });
  });

  test('blank document', () {
    final WoDocument doc = WoDocument.blank(random: Random(7));
    expect(doc.isModified, isFalse);
    expect(doc.text, '');
    final WoParagraph paragraph = doc.paragraphs.single;
    expect(woIsValidParaId(paragraph.paraId!), isTrue);
    final WoSectionProperties section = doc.sections.single.properties;
    expect((section.pageWidth, section.pageHeight, section.marginLeft), (11906, 16838, 1440));
    final WoDocument again = WoDocument.read(doc.save());
    expect(again.paragraphs.single.paraId, paragraph.paraId);
    expect(again.package.partNames, containsAll(<String>['word/styles.xml', 'word/settings.xml', 'word/theme/theme1.xml']));
    expect(WoDocument.blank(bare: true).package.partNames, <String>['[Content_Types].xml', '_rels/.rels', 'word/document.xml']);
    expect(woComparePackages(doc.package, again.package), isEmpty);
    expect(again.ensureParaIds(), 0);
  });

  test('a blank document says how it looks', () {
    final WoDocument doc = WoDocument.blank(random: Random(7));
    expect(doc.formats.compatibilityMode, 15);
    WoParagraph paragraph() => doc.paragraphs.first;
    doc.apply(WoInsertText(paragraph(), 0, 'text'));
    WoRunFormat run() => doc.formats.runFormat(paragraph(), paragraph().runs.first);
    expect((run().font, run().fontSize), ('Calibri', 22));
    final WoParagraphFormat format = doc.formats.paragraphFormat(paragraph());
    expect((format.spaceAfter, format.lineSpacing, format.widowControl), (160, 259, true));
    // styles added later fit in
    doc.apply(WoSetParagraphStyle((paragraph: paragraph(), offset: 0), (paragraph: paragraph(), offset: 4), 'Heading 1'));
    expect((run().font, run().fontSize, run().color), ('Calibri Light', 32, '2F5496'));
    doc.apply(WoInsertTable(paragraph(), 4, rows: 1, columns: 1));
    final String styles = doc.package.xmlOf(doc.package.stylesPart!).toXmlString();
    expect(styles, contains('<w:name w:val="Table Grid"/><w:basedOn w:val="TableNormal"/>'));
    expect('w:default="1" w:styleId="Normal"'.allMatches(styles), hasLength(1));
  });

  group('changing', () {
    test('run properties are inserted in schema order', () {
      final WoDocument doc = WoDocument.read(_docx(
          '<w:p><w:r><w:rPr><w:rFonts w:ascii="Arial"/><w:sz w:val="24"/></w:rPr><w:t>x</w:t></w:r><w:r><w:t>y</w:t></w:r></w:p>'));
      final List<WoRun> runs = doc.paragraphs.single.runs;
      runs[0].properties.bold = true;
      runs[0].properties.italic = false;
      runs[0].properties.underline = 'double';
      runs[1].properties.fontSize = 32;
      expect(doc.isModified, isTrue);
      final String xml = _savedXml(doc);
      expect(xml, contains('<w:rPr><w:rFonts w:ascii="Arial"/><w:b/><w:bCs/><w:i w:val="0"/><w:iCs w:val="0"/>'
          '<w:sz w:val="24"/><w:u w:val="double"/></w:rPr>'));
      expect(xml, contains('<w:r><w:rPr><w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr><w:t>y</w:t></w:r>'));
      runs[0].properties.bold = null;
      expect(_savedXml(doc), contains('<w:rPr><w:rFonts w:ascii="Arial"/><w:i w:val="0"/>'));
    });

    test('run text', () {
      final WoDocument doc = WoDocument.read(_docx(
          '<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>old</w:t></w:r><w:r><w:drawing/></w:r></w:p>'));
      final List<WoRun> runs = doc.paragraphs.single.runs;
      runs[0].text = ' new\tline\nend <&>';
      expect(runs[0].text, ' new\tline\nend <&>');
      expect(_savedXml(doc), contains('<w:r><w:rPr><w:b/></w:rPr><w:t xml:space="preserve"> new</w:t><w:tab/>'
          '<w:t>line</w:t><w:br/><w:t>end &lt;&amp;></w:t></w:r>'));
      expect(runs[1].isTextOnly, isFalse);
      expect(() => runs[1].text = 'x', throwsA(isA<WoDocxException>()));
    });

    test('run text: page break, hyphens, characters XML does not allow', () {
      final WoDocument doc = WoDocument.read(_docx('<w:p><w:r><w:t>old</w:t></w:r></w:p>'));
      final WoRun run = doc.paragraphs.single.runs.single;
      const String text = 'a\fb\u2011c\u00ADd \u{1F600}';
      run.text = text;
      expect(run.text, text);
      expect(_savedXml(doc), contains('<w:r><w:t>a</w:t><w:br w:type="page"/><w:t>b</w:t><w:noBreakHyphen/>'
          '<w:t>c</w:t><w:softHyphen/><w:t>d \u{1F600}</w:t></w:r>'));
      for (final String bad in <String>['x\u0001', 'x\r', 'x\u{FFFE}', 'x$woObjectCharacter', 'x\uD800']) {
        expect(() => run.text = bad, throwsA(isA<WoDocxException>()), reason: bad);
        expect(run.text, text, reason: 'unchanged after $bad');
      }
      expect(WoDocument.read(doc.save()).paragraphs.single.text, text);
    });

    test('paragraph properties', () {
      final WoDocument doc = WoDocument.read(_docx(
          '<w:p><w:pPr><w:jc w:val="left"/><w:rPr><w:b/></w:rPr></w:pPr><w:r><w:t>x</w:t></w:r></w:p><w:p><w:r><w:t>y</w:t></w:r></w:p>'));
      final List<WoParagraph> ps = doc.paragraphs.toList();
      ps[0].properties.styleId = 'Heading1';
      ps[0].properties.spaceAfter = 200;
      ps[0].properties.indentFirstLine = -240;
      ps[0].properties.numbering = (numId: 2, level: 0);
      ps[0].properties.keepWithNext = true;
      ps[1].properties.alignment = 'center';
      String xml = _savedXml(doc);
      expect(xml, contains('<w:pPr><w:pStyle w:val="Heading1"/><w:keepNext/>'
          '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="2"/></w:numPr>'
          '<w:spacing w:after="200"/><w:ind w:hanging="240"/><w:jc w:val="left"/><w:rPr><w:b/></w:rPr></w:pPr>'));
      expect(xml, contains('"><w:pPr><w:jc w:val="center"/></w:pPr><w:r>'));
      ps[0].properties.indentFirstLine = null;
      ps[0].properties.spaceAfter = null;
      xml = _savedXml(doc);
      expect(xml, contains('</w:numPr><w:jc w:val="left"/>'));
    });

    test('other prefix for the main namespace', () {
      final WoDocument doc = WoDocument.read(_docx('<w:p><w:r><w:t>x</w:t></w:r></w:p>'));
      final XmlDocument xml = doc.package.xmlOf('word/document.xml');
      expect(xml.rootElement.name.prefix, 'w');
      doc.paragraphs.single.runs.single.properties.bold = true;
      expect(doc.paragraphs.single.runs.single.properties.bold, isTrue);
    });
  });
}
