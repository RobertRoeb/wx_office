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


WoTextPoint at(WoDocument d, int i, int offset) => (paragraph: d.paragraphs.elementAt(i), offset: offset);

const String germanStyles = '<w:style w:type="paragraph" w:default="1" w:styleId="Standard"><w:name w:val="Normal"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="berschrift1"><w:name w:val="heading 1"/><w:basedOn w:val="Standard"/>'
    '<w:pPr><w:spacing w:before="480"/></w:pPr></w:style>';

String plain(String text) => '<w:p><w:r><w:t>$text</w:t></w:r></w:p>';

void main() {
  test('a built-in style in a document without styles, undo, save', () {
    final WoDocument d = WoDocument.blank(random: Random(1), bare: true);
    final WoHistory history = WoHistory(d);
    history.transact('t', () => history.apply(WoInsertText(d.paragraphs.first, 0, 'Titel')));
    final String before = d.package.xmlOf(d.mainPart).toXmlString();
    final WoParagraphFormat plainFormat = d.formats.paragraphFormat(d.paragraphs.first);
    history.transact('s', () => history.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 0, 0), 'Heading 1')));
    final WoParagraph p = d.paragraphs.first;
    expect(d.formats.paragraphStyleName(p), 'heading 1');
    expect(d.formats.paragraphFormat(p).spaceBefore, 240);
    expect(d.formats.paragraphFormat(p).keepWithNext, isTrue);
    expect(d.formats.runFormat(p, p.runs.first).fontSize, 32);
    expect(d.formats.runFormat(p, p.runs.first).color, '2F5496');
    history.undo();
    expect(d.package.xmlOf(d.mainPart).toXmlString(), before);
    // the new styles part does not change the paragraphs without a style
    final WoParagraphFormat now = d.formats.paragraphFormat(d.paragraphs.first);
    expect((now.widowControl, now.spaceAfter, now.lineSpacing), (plainFormat.widowControl, plainFormat.spaceAfter, plainFormat.lineSpacing));
    history.redo();
    final WoDocument read = WoDocument.read(d.save());
    expect(read.formats.paragraphStyleName(read.paragraphs.first), 'heading 1');
  });

  test('a style of the document by name; Normal removes pStyle', () {
    final WoDocument d = doc('${plain('a')}${plain('b')}', styles: germanStyles);
    d.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 1, 1), 'Heading 1'));
    expect(d.package.xmlOf(d.mainPart).toXmlString(), contains('<w:pStyle w:val="berschrift1"/>'));
    expect(d.formats.paragraphFormat(d.paragraphs.last).spaceBefore, 480);
    expect(d.package.xmlOf(d.package.stylesPart!).toXmlString(), isNot(contains('Heading1')));
    d.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 1, 1), 'Normal'));
    expect(d.package.xmlOf(d.mainPart).toXmlString(), isNot(contains('pStyle')));
    expect(d.formats.paragraphStyleName(d.paragraphs.first), 'Normal');
  });

  test('a missing built-in style is based on the Normal of the document', () {
    final WoDocument d = doc('${plain('a')}${plain('b')}', styles: germanStyles);
    d.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 1, 0), 'Title'));
    final String styles = d.package.xmlOf(d.package.stylesPart!).toXmlString();
    expect(styles, contains('<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Standard"/>'));
    expect(<String?>[for (final WoParagraph p in d.paragraphs) d.formats.paragraphStyleName(p)], <String?>['Title', 'Normal']);
    expect(d.formats.runFormat(d.paragraphs.first, d.paragraphs.first.runs.first).fontSize, 56);
  });

  test('an unknown style is refused', () {
    final WoDocument d = doc(plain('a'), styles: germanStyles);
    expect(() => d.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 0, 0), 'Fancy')), throwsA(isA<WoDocxException>()));
  });

  test('the style that follows a heading', () {
    final WoDocument d = WoDocument.blank(random: Random(1), bare: true);
    d.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 0, 0), 'Heading 2'));
    expect(d.formats.nextParagraphStyleName(d.paragraphs.first), 'Normal');
    d.apply(WoSetParagraphStyle(at(d, 0, 0), at(d, 0, 0), 'Normal'));
    expect(d.formats.nextParagraphStyleName(d.paragraphs.first), isNull);
  });
}
