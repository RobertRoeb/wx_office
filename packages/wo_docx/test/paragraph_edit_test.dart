import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// A .docx built in memory with the given body and styles, so that these
// tests also run in the browser.
Uint8List _docx(String body, {String? styles}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/>'
      '${styles == null ? '' : '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'}'
      '</Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  if (styles != null) {
    add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$woRelStyles" Target="styles.xml"/></Relationships>');
    add('word/styles.xml', '<w:styles xmlns:w="$_w">$styles</w:styles>');
  }
  add('word/document.xml', '<w:document xmlns:w="$_w" xmlns:w14="$woNsW14" xmlns:r="$woNsR"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

WoDocument doc(String body, {String? styles}) => WoDocument.read(_docx(body, styles: styles), random: Random(1));

String bodyXml(WoDocument d) => d.package
    .xmlOf(d.mainPart)
    .rootElement
    .childElements
    .singleWhere((XmlElement e) => e.name.local == 'body' && e.name.namespaceUri == _w)
    .toXmlString();

// The body without the namespace declarations, for short expectations.
String body(WoDocument d) {
  final String xml = bodyXml(d);
  return xml.substring(xml.indexOf('>') + 1, xml.lastIndexOf('<'));
}

WoParagraph para(WoDocument d, int i) => d.body.paragraphs.elementAt(i);

WoChange format(WoDocument d, (int, int) a, (int, int) b, WoParagraphSettings s) => d.apply(WoFormatParagraphs(
    (paragraph: para(d, a.$1), offset: a.$2), (paragraph: para(d, b.$1), offset: b.$2), s));

WoParagraphFormat effective(WoDocument d, int i) => d.formats.paragraphFormat(para(d, i));

const String heading = '<w:style w:type="paragraph" w:styleId="H"><w:name w:val="heading 1"/>'
    '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="0"/><w:jc w:val="center"/></w:pPr></w:style>';

void main() {
  test('alignment, undo and redo', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    final WoChange c = format(d, (0, 1), (0, 1), const WoParagraphSettings(alignment: 'center'));
    expect(body(d), '<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>one</w:t></w:r></w:p>');
    expect(c.caret.offset, 1);
    c.undo();
    expect(bodyXml(d), before);
    c.redo();
    expect(effective(d, 0).alignment, 'center');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(alignment: 'left'));
    expect(body(d), '<w:p><w:r><w:t>one</w:t></w:r></w:p>');
  });

  test('only what the style does not give is written', () {
    final WoDocument d = doc('<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>', styles: heading);
    format(d, (0, 0), (0, 0), const WoParagraphSettings(alignment: 'center', spaceBefore: 240, spaceAfter: 0));
    expect(body(d), '<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(alignment: 'left', spaceAfter: 120));
    expect(body(d),
        '<w:p><w:pPr><w:pStyle w:val="H"/><w:spacing w:after="120"/><w:jc w:val="left"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(alignment: 'center', spaceAfter: 0));
    expect(body(d), '<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>');
  });

  test('indents, first line and hanging, schema order', () {
    final WoDocument d = doc('<w:p><w:pPr><w:keepNext/><w:ind w:leftChars="200" w:left="400" w:hanging="200"/>'
        '<w:rPr><w:b/></w:rPr></w:pPr><w:r><w:t>x</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(indentLeft: 720, indentRight: 360, indentFirstLine: 284));
    expect(body(d),
        '<w:p><w:pPr><w:keepNext/><w:ind w:left="720" w:right="360" w:firstLine="284"/><w:rPr><w:b/></w:rPr></w:pPr>'
        '<w:r><w:t>x</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(indentFirstLine: -360, indentRight: 0));
    expect(body(d),
        '<w:p><w:pPr><w:keepNext/><w:ind w:left="720" w:hanging="360"/><w:rPr><w:b/></w:rPr></w:pPr><w:r><w:t>x</w:t></w:r></w:p>');
    final WoParagraphFormat f = effective(d, 0);
    expect((f.indentLeft, f.indentRight, f.indentFirstLine), (720, 0, -360));
  });

  test('increase and decrease indent go to the tab grid of each paragraph', () {
    const String x = '<w:r><w:t>x</w:t></w:r>';
    final WoDocument d = doc('<w:p>$x</w:p><w:p><w:pPr><w:ind w:left="300"/></w:pPr>$x</w:p>'
        '<w:p><w:pPr><w:ind w:left="1440"/></w:pPr>$x</w:p>');
    format(d, (0, 0), (2, 0), const WoParagraphSettings(indentSteps: 1));
    // the range ends at the start of the third paragraph: it is left out
    expect(<int>[for (int i = 0; i < 3; i++) effective(d, i).indentLeft], <int>[720, 720, 1440]);
    format(d, (0, 0), (2, 1), const WoParagraphSettings(indentSteps: -1));
    expect(<int>[for (int i = 0; i < 3; i++) effective(d, i).indentLeft], <int>[0, 0, 720]);
    format(d, (0, 0), (1, 0), const WoParagraphSettings(indentSteps: -1));
    expect(effective(d, 0).indentLeft, 0);
    // back at 0, which no style changes: no direct indent is left
    expect(body(d), startsWith('<w:p>$x</w:p><w:p>$x</w:p>'));
  });

  test('spacing: lines and auto spacing win over twips and go', () {
    final WoDocument d = doc('<w:p><w:pPr><w:spacing w:before="100" w:beforeLines="50" w:after="200" '
        'w:afterAutospacing="1" w:line="240" w:lineRule="auto"/></w:pPr></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(spaceBefore: 0, spaceAfter: 160, lineSpacing: 360));
    expect(body(d), '<w:p><w:pPr><w:spacing w:after="160" w:line="360" w:lineRule="auto"/></w:pPr></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(lineSpacing: 280, lineRule: 'exact'));
    final WoParagraphFormat f = effective(d, 0);
    expect((f.lineSpacing, f.lineRule, f.spaceAfter), (280, 'exact', 160));
    format(d, (0, 0), (0, 0), const WoParagraphSettings(lineSpacing: 240, spaceAfter: 0));
    expect(body(d), '<w:p/>');
  });

  test('an empty paragraph at the end of the range is formatted', () {
    final WoDocument d = doc('<w:p><w:r><w:t>a</w:t></w:r></w:p><w:p/>');
    format(d, (0, 0), (1, 0), const WoParagraphSettings(alignment: 'right'));
    expect(effective(d, 1).alignment, 'right');
  });

  test('shading', () {
    final WoDocument d = doc('<w:p><w:pPr><w:shd w:val="clear" w:color="auto" w:fill="D9D9D9" w:themeFill="background1"/></w:pPr></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(shading: 'fff2cc'));
    expect(body(d), '<w:p><w:pPr><w:shd w:val="clear" w:color="auto" w:fill="FFF2CC"/></w:pPr></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(shading: 'none'));
    expect(body(d), '<w:p/>');
    expect(effective(d, 0).shading, isNull);
  });

  test('paragraphs in tables between, not in the cell of an end', () {
    final WoDocument d = doc('<w:p><w:r><w:t>a</w:t></w:r></w:p>'
        '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
        '<w:p><w:r><w:t>b</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    final WoChange c = format(d, (2, 1), (0, 0), const WoParagraphSettings(alignment: 'right'));
    expect(<String>[for (final WoParagraph p in d.body.paragraphs) d.formats.paragraphFormat(p).alignment],
        <String>['right', 'right', 'right']);
    c.undo();
    expect(bodyXml(d), before);
  });

  test('where a page may end', () {
    // on: without a value; off: only where the style (or the default) says on
    final WoDocument d = doc('<w:p><w:pPr><w:jc w:val="center"/></w:pPr></w:p><w:p><w:pPr><w:pStyle w:val="H"/></w:pPr></w:p>',
        styles: heading);
    final String before = bodyXml(d);
    final WoChange c = format(d, (0, 0), (0, 0),
        const WoParagraphSettings(keepWithNext: true, keepLines: true, pageBreakBefore: true, widowControl: false));
    expect(body(d), startsWith('<w:p><w:pPr><w:keepNext/><w:keepLines/><w:pageBreakBefore/><w:widowControl w:val="0"/><w:jc '));
    c.undo();
    expect(bodyXml(d), before);
    format(d, (1, 0), (1, 0), const WoParagraphSettings(keepWithNext: false));
    expect(body(d), endsWith('<w:pStyle w:val="H"/><w:keepNext w:val="0"/></w:pPr></w:p>'));
    expect(effective(d, 1).keepWithNext, isFalse);
    format(d, (1, 0), (1, 0), const WoParagraphSettings(keepWithNext: true));
    expect(bodyXml(d), before, reason: 'as the style says');
  });

  test('refused values change nothing', () {
    final WoDocument d = doc('<w:p><w:r><w:t>abc</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    for (final WoParagraphSettings s in const <WoParagraphSettings>[
      WoParagraphSettings(alignment: 'middle'),
      WoParagraphSettings(spaceBefore: -1),
      WoParagraphSettings(indentLeft: 40000),
      WoParagraphSettings(lineSpacing: 0),
      WoParagraphSettings(lineRule: 'exact'),
      WoParagraphSettings(shading: 'grey'),
    ]) {
      expect(() => format(d, (0, 0), (0, 3), s), throwsA(isA<WoDocxException>()), reason: '$s');
    }
    expect(bodyXml(d), before);
  });

  test('borders', () {
    final WoDocument d = doc('<w:p><w:pPr><w:pBdr><w:left w:val="double" w:sz="12" w:space="9" w:color="FF0000"/></w:pBdr></w:pPr></w:p>');
    final String before = bodyXml(d);
    const String bottom = '<w:bottom w:val="single" w:sz="4" w:space="1" w:color="auto"/>';
    final WoChange c = format(d, (0, 0), (0, 0), const WoParagraphSettings(borders: WoParagraphEdges.bottom));
    expect(body(d), '<w:p><w:pPr><w:pBdr><w:left w:val="double" w:sz="12" w:space="9" w:color="FF0000"/>$bottom</w:pBdr></w:pPr></w:p>');
    c.undo();
    expect(bodyXml(d), before);
    format(d, (0, 0), (0, 0), const WoParagraphSettings(borders: WoParagraphEdges.all));
    expect(body(d), '<w:p><w:pPr><w:pBdr><w:top w:val="single" w:sz="4" w:space="1" w:color="auto"/>'
        '<w:left w:val="single" w:sz="4" w:space="4" w:color="auto"/>$bottom'
        '<w:right w:val="single" w:sz="4" w:space="4" w:color="auto"/>'
        '<w:between w:val="single" w:sz="4" w:space="1" w:color="auto"/></w:pBdr></w:pPr></w:p>');
    format(d, (0, 0), (0, 0), const WoParagraphSettings(borders: WoParagraphEdges.outside));
    expect(effective(d, 0).borders!.between, isNull);
    expect(effective(d, 0).borders!.top, (line: (style: 'single', size: 4, color: null), space: 1));
    format(d, (0, 0), (0, 0), const WoParagraphSettings(borders: WoParagraphEdges.none));
    expect(body(d), '<w:p/>');
    expect(effective(d, 0).borders, isNull);
  });
}
