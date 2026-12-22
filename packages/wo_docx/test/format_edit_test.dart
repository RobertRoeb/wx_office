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

WoChange format(WoDocument d, (int, int) a, (int, int) b, WoCharacterFormat f) => d.apply(WoFormatText(
    (paragraph: para(d, a.$1), offset: a.$2), (paragraph: para(d, b.$1), offset: b.$2), f));

const String heading = '<w:style w:type="paragraph" w:styleId="H"><w:name w:val="heading 1"/>'
    '<w:rPr><w:b/><w:sz w:val="32"/><w:color w:val="2F5496"/></w:rPr></w:style>';

void main() {
  test('bold in the middle of a run splits it', () {
    final WoDocument d = doc('<w:p><w:r><w:t>Hello world</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    final WoChange c = format(d, (0, 2), (0, 7), const WoCharacterFormat(bold: true));
    expect(body(d),
        '<w:p><w:r><w:t>He</w:t></w:r><w:r><w:rPr><w:b/><w:bCs/></w:rPr><w:t>llo w</w:t></w:r><w:r><w:t>orld</w:t></w:r></w:p>');
    c.undo();
    expect(bodyXml(d), before);
    c.redo();
    expect(para(d, 0).text, 'Hello world');
  });

  test('taking bold away again joins the runs', () {
    final WoDocument d = doc('<w:p><w:r><w:t>Hello world</w:t></w:r></w:p>');
    format(d, (0, 2), (0, 7), const WoCharacterFormat(bold: true));
    format(d, (0, 0), (0, 11), const WoCharacterFormat(bold: false));
    expect(body(d), '<w:p><w:r><w:t>Hello world</w:t></w:r></w:p>');
  });

  test('keeps the other properties and the order of the schema', () {
    final WoDocument d = doc('<w:p><w:r><w:rPr><w:i/><w:sz w:val="28"/></w:rPr><w:t>abc</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 3), const WoCharacterFormat(bold: true, color: 'ff0000', underline: 'single'));
    expect(body(d),
        '<w:p><w:r><w:rPr><w:b/><w:bCs/><w:i/><w:color w:val="FF0000"/><w:sz w:val="28"/><w:u w:val="single"/></w:rPr>'
        '<w:t>abc</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 3), const WoCharacterFormat(color: 'auto', underline: 'none', italic: false));
    expect(body(d), '<w:p><w:r><w:rPr><w:b/><w:bCs/><w:sz w:val="28"/></w:rPr><w:t>abc</w:t></w:r></w:p>');
  });

  test('only what the style does not give is written', () {
    final WoDocument d = doc('<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>', styles: heading);
    // already bold and 16 pt in the heading: nothing changes
    format(d, (0, 0), (0, 5), const WoCharacterFormat(bold: true, fontSize: 32, color: '2f5496'));
    expect(body(d), '<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>');
    // not bold: needs w:b w:val="0"; automatic colour: w:color auto
    format(d, (0, 0), (0, 5), const WoCharacterFormat(bold: false, color: 'auto'));
    expect(body(d),
        '<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:rPr><w:b w:val="0"/><w:bCs w:val="0"/><w:color w:val="auto"/></w:rPr>'
        '<w:t>Title</w:t></w:r></w:p>');
    // and back: the direct formatting goes again
    format(d, (0, 0), (0, 5), const WoCharacterFormat(bold: true, color: '2F5496'));
    expect(body(d), '<w:p><w:pPr><w:pStyle w:val="H"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p>');
    final WoRunFormat f = d.formats.runFormat(para(d, 0), para(d, 0).runs.first);
    expect(f.bold, isTrue);
  });

  test('a theme colour is replaced', () {
    final WoDocument d =
        doc('<w:p><w:r><w:rPr><w:color w:val="4472C4" w:themeColor="accent1"/></w:rPr><w:t>abc</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 3), const WoCharacterFormat(color: '00B050'));
    expect(body(d), '<w:p><w:r><w:rPr><w:color w:val="00B050"/></w:rPr><w:t>abc</w:t></w:r></w:p>');
  });

  test('font, size, highlight, superscript', () {
    final WoDocument d = doc('<w:p><w:r><w:rPr><w:rFonts w:asciiTheme="minorHAnsi" w:hAnsiTheme="minorHAnsi"/></w:rPr>'
        '<w:t>x2</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 2), const WoCharacterFormat(font: 'Carlito', fontSize: 24, highlight: 'yellow'));
    format(d, (0, 1), (0, 2), const WoCharacterFormat(verticalAlign: 'superscript'));
    expect(body(d),
        '<w:p><w:r><w:rPr><w:rFonts w:ascii="Carlito" w:hAnsi="Carlito" w:eastAsia="Carlito" w:cs="Carlito"/>'
        '<w:sz w:val="24"/><w:szCs w:val="24"/><w:highlight w:val="yellow"/></w:rPr><w:t>x</w:t></w:r>'
        '<w:r><w:rPr><w:rFonts w:ascii="Carlito" w:hAnsi="Carlito" w:eastAsia="Carlito" w:cs="Carlito"/>'
        '<w:sz w:val="24"/><w:szCs w:val="24"/><w:highlight w:val="yellow"/><w:vertAlign w:val="superscript"/></w:rPr>'
        '<w:t>2</w:t></w:r></w:p>');
    format(d, (0, 0), (0, 2), const WoCharacterFormat(verticalAlign: 'baseline', highlight: 'none'));
    expect(para(d, 0).runs.length, 1);
  });

  test('across paragraphs: the marks inside the range too', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p><w:p/>'
        '<w:p><w:pPr><w:rPr><w:ins w:id="1" w:author="A" w:date="2020-01-01T00:00:00Z"/></w:rPr></w:pPr><w:r><w:t>two</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>three</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    final WoChange c = format(d, (0, 1), (3, 2), const WoCharacterFormat(italic: true));
    expect(body(d),
        '<w:p><w:pPr><w:rPr><w:i/><w:iCs/></w:rPr></w:pPr><w:r><w:t>o</w:t></w:r><w:r><w:rPr><w:i/><w:iCs/></w:rPr><w:t>ne</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:rPr><w:i/><w:iCs/></w:rPr></w:pPr></w:p>'
        '<w:p><w:pPr><w:rPr><w:ins w:id="1" w:author="A" w:date="2020-01-01T00:00:00Z"/><w:i/><w:iCs/></w:rPr></w:pPr>'
        '<w:r><w:rPr><w:i/><w:iCs/></w:rPr><w:t>two</w:t></w:r></w:p>'
        '<w:p><w:r><w:rPr><w:i/><w:iCs/></w:rPr><w:t>th</w:t></w:r><w:r><w:t>ree</w:t></w:r></w:p>');
    expect(c.paragraphs.length, 4);
    c.undo();
    expect(bodyXml(d), before);
  });

  test('the mark of the last paragraph when all its text is in the range', () {
    // all of a list: the label of the last item follows (it takes the mark)
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p><w:p><w:r><w:t>two</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    final WoChange c = format(d, (0, 0), (1, 3), const WoCharacterFormat(bold: true));
    expect(body(d),
        '<w:p><w:pPr><w:rPr><w:b/><w:bCs/></w:rPr></w:pPr><w:r><w:rPr><w:b/><w:bCs/></w:rPr><w:t>one</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:rPr><w:b/><w:bCs/></w:rPr></w:pPr><w:r><w:rPr><w:b/><w:bCs/></w:rPr><w:t>two</w:t></w:r></w:p>');
    c.undo();
    expect(bodyXml(d), before);
    // not when the range ends before the end of the last paragraph, and
    // not for a single paragraph
    final WoDocument e = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p><w:p><w:r><w:t>two</w:t></w:r></w:p>');
    format(e, (0, 0), (1, 2), const WoCharacterFormat(bold: true));
    format(e, (1, 0), (1, 3), const WoCharacterFormat(italic: true));
    expect(body(e).split('<w:p>')[2].startsWith('<w:pPr>'), isFalse);
  });

  test('tables between are formatted as a whole', () {
    final WoDocument d = doc('<w:p><w:r><w:t>a</w:t></w:r></w:p>'
        '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
        '<w:p><w:r><w:t>b</w:t></w:r></w:p>');
    format(d, (0, 0), (2, 1), const WoCharacterFormat(strike: true));
    for (final WoParagraph p in d.body.paragraphs) {
      expect(p.runs.every((WoRun r) => r.properties.strike == true), isTrue, reason: p.text);
    }
  });

  test('runs in hyperlinks, fields stay whole', () {
    final WoDocument d = doc('<w:p><w:hyperlink r:id="x"><w:r><w:t>link text</w:t></w:r></w:hyperlink>'
        '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText>PAGE</w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>1</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>');
    format(d, (0, 5), (0, 10), const WoCharacterFormat(bold: true));
    final String xml = body(d);
    expect(xml, contains('<w:hyperlink r:id="x"><w:r><w:t xml:space="preserve">link </w:t></w:r><w:r><w:rPr><w:b/><w:bCs/></w:rPr><w:t>text</w:t></w:r></w:hyperlink>'));
    expect(xml, contains('<w:r><w:rPr><w:b/><w:bCs/></w:rPr><w:t>1</w:t></w:r>'));
    // the runs of the field are not joined
    expect(XmlDocument.parse('<x xmlns:w="$_w" xmlns:r="$woNsR">$xml</x>').findAllElements('w:fldChar').length, 3);
  });

  test('an empty range and refused values', () {
    final WoDocument d = doc('<w:p><w:r><w:t>abc</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    format(d, (0, 1), (0, 1), const WoCharacterFormat(bold: true));
    expect(bodyXml(d), before);
    expect(() => format(d, (0, 0), (0, 3), const WoCharacterFormat(color: 'red')), throwsA(isA<WoDocxException>()));
    expect(() => format(d, (0, 0), (0, 3), const WoCharacterFormat(highlight: 'orange')), throwsA(isA<WoDocxException>()));
    expect(() => format(d, (0, 0), (0, 3), const WoCharacterFormat(fontSize: 0)), throwsA(isA<WoDocxException>()));
    expect(bodyXml(d), before);
  });

  test('typing after formatted text takes its formatting', () {
    final WoDocument d = doc('<w:p><w:r><w:t>abc</w:t></w:r></w:p>');
    format(d, (0, 1), (0, 3), const WoCharacterFormat(bold: true));
    d.apply(WoInsertText(para(d, 0), 3, 'd'));
    expect(para(d, 0).runs.map((WoRun r) => '${r.properties.bold == true ? '*' : ''}${r.text}').toList(), <String>['a', '*bcd']);
  });
}
