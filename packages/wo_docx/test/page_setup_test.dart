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


WoChange setup(WoDocument d, int section, WoPageSetup s) =>
    d.apply(WoSetPageSetup(section, s, caret: (paragraph: para(d, 0), offset: 1)));

void main() {
  const String sect = '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="708" w:footer="708" w:gutter="0"/>'
      '<w:cols w:space="708"/></w:sectPr>';

  test('size, landscape and margins of the last section; undo and redo', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p>$sect');
    final String before = bodyXml(d);
    final WoChange c = setup(d, 0, const WoPageSetup(landscape: true, marginLeft: 720, marginRight: 720));
    WoSectionProperties p = d.sections.single.properties;
    expect((p.pageWidth, p.pageHeight, p.isLandscape), (16838, 11906, true));
    expect((p.marginLeft, p.marginRight, p.marginTop), (720, 720, 1440));
    expect(body(d), contains('<w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/>'));
    expect(body(d), contains('<w:cols w:space="708"/>'));
    expect(c.caret.offset, 1);
    expect(c.paragraphs, isEmpty);
    c.undo();
    expect(bodyXml(d), before);
    c.redo();
    expect(d.sections.single.properties.isLandscape, isTrue);
    // a portrait size keeps the landscape orientation
    setup(d, 0, const WoPageSetup(pageWidth: 12240, pageHeight: 15840));
    p = d.sections.single.properties;
    expect((p.pageWidth, p.pageHeight), (15840, 12240));
    setup(d, 0, const WoPageSetup(landscape: false));
    p = d.sections.single.properties;
    expect((p.pageWidth, p.pageHeight, p.isLandscape), (12240, 15840, false));
    expect(body(d), contains('<w:pgSz w:w="12240" w:h="15840"/>'));
  });

  test('the margins turn with the page, as in Word', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p>$sect');
    (int?, int?, int?, int?) margins() {
      final WoSectionProperties p = d.sections.single.properties;
      return (p.marginTop, p.marginBottom, p.marginLeft, p.marginRight);
    }

    // measured in Word for Mac: 40, 50, 60, 70 pt become 70, 60, 40, 50
    setup(d, 0, const WoPageSetup(marginTop: 800, marginBottom: 1000, marginLeft: 1200, marginRight: 1400));
    final WoChange c = setup(d, 0, const WoPageSetup(landscape: true));
    expect(margins(), (1400, 1200, 800, 1000));
    c.undo();
    expect(margins(), (800, 1000, 1200, 1400));
    c.redo();
    // landscape already, or only another paper size: nothing turns
    setup(d, 0, const WoPageSetup(landscape: true));
    setup(d, 0, const WoPageSetup(pageWidth: 12240, pageHeight: 15840));
    expect(margins(), (1400, 1200, 800, 1000));
    // back: the margins from before
    setup(d, 0, const WoPageSetup(landscape: false));
    expect(margins(), (800, 1000, 1200, 1400));
    // given margins are those of the turned page
    setup(d, 0, const WoPageSetup(landscape: true, marginLeft: 500));
    expect(margins(), (1400, 1200, 500, 1000));
  });

  test('a body without section properties gets them, in schema order', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p>');
    final String before = bodyXml(d);
    final WoChange c = setup(d, 0, const WoPageSetup(marginTop: 720));
    expect(body(d),
        endsWith('<w:sectPr><w:pgSz w:w="12240" w:h="15840"/>'
            '<w:pgMar w:top="720" w:right="1440" w:bottom="1440" w:left="1440" w:header="708" w:footer="708" w:gutter="0"/>'
            '</w:sectPr>'));
    c.undo();
    expect(bodyXml(d), before);
  });

  test('a section ending in a paragraph; only that one changes', () {
    final WoDocument d = doc('<w:p><w:pPr><w:sectPr><w:type w:val="nextPage"/><w:cols/></w:sectPr></w:pPr>'
        '<w:r><w:t>one</w:t></w:r></w:p><w:p><w:r><w:t>two</w:t></w:r></w:p>$sect');
    setup(d, 0, const WoPageSetup(pageWidth: 8391, pageHeight: 11906));
    expect(d.sections.length, 2);
    expect((d.sections[0].properties.pageWidth, d.sections[1].properties.pageWidth), (8391, 11906));
    expect(body(d), contains('<w:sectPr><w:type w:val="nextPage"/><w:pgSz w:w="8391" w:h="11906"/><w:pgMar'));
    expect(d.sectionIndexOf(para(d, 0)), 0);
    expect(d.sectionIndexOf(para(d, 1)), 1);
    // the paragraph is the same element: the caret stays valid
    expect(para(d, 0).text, 'one');
  });

  test('refused values', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p>$sect');
    final String before = bodyXml(d);
    expect(() => setup(d, 0, const WoPageSetup(marginLeft: 6000, marginRight: 5500)), throwsA(isA<WoDocxException>()));
    expect(() => setup(d, 0, const WoPageSetup(pageWidth: 0)), throwsA(isA<WoDocxException>()));
    expect(() => setup(d, 1, const WoPageSetup(marginTop: 720)), throwsA(isA<WoDocxException>()));
    expect(bodyXml(d), before);
  });
}
