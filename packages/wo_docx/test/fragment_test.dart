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

const String styles = '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="H1"><w:name w:val="heading 1"/></w:style>'
    '<w:style w:type="character" w:styleId="Em"><w:name w:val="Emphasis"/></w:style>';

const String otherStyles = '<w:style w:type="paragraph" w:default="1" w:styleId="Standard"><w:name w:val="Normal"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="berschrift1"><w:name w:val="heading 1"/></w:style>';

void main() {
  test('a fragment of one paragraph goes into the line', () {
    final WoDocument d = doc('<w:p><w:r><w:t>ab</w:t></w:r><w:r><w:rPr><w:b/></w:rPr><w:t>cd</w:t></w:r></w:p>');
    final WoFragment f = d.copyFragment(at(d, 0, 3), at(d, 0, 1));
    expect((f.length, f.text), (1, 'bc'));
    final WoChange change = d.apply(WoInsertFragment(para(d, 0), 4, f));
    expect(para(d, 0).text, 'abcdbc');
    expect(body(d), '<w:p><w:r><w:t>ab</w:t></w:r><w:r><w:rPr><w:b/></w:rPr><w:t>cd</w:t></w:r>'
        '<w:r><w:t>b</w:t></w:r><w:r><w:rPr><w:b/></w:rPr><w:t>c</w:t></w:r></w:p>');
    expect(change.caret.offset, 6);
    // in the middle of a run
    d.apply(WoInsertFragment(para(d, 0), 1, f));
    expect(para(d, 0).text, 'abcbcdbc');
  });

  test('several paragraphs: copied marks come along, undo is exact', () {
    final WoDocument d = doc('<w:p><w:pPr><w:pStyle w:val="H1"/></w:pPr><w:r><w:t>Head</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>body</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>XY</w:t></w:r></w:p>', styles: styles);
    final WoFragment f = d.copyFragment(at(d, 0, 2), at(d, 1, 2));
    expect(f.text, 'ad\nbo');
    final String before = body(d);
    final WoChange change = d.apply(WoInsertFragment(para(d, 2), 1, f));
    expect(<String>[for (final WoParagraph p in d.paragraphs) p.text], <String>['Head', 'body', 'Xad', 'boY']);
    expect(d.formats.paragraphStyleName(para(d, 2)), 'heading 1');
    expect(d.formats.paragraphStyleName(para(d, 3)), 'Normal');
    expect(d.formats.paragraphFormat(para(d, 3)).alignment, isNot('center'));
    expect((change.caret.paragraph.text, change.caret.offset), ('boY', 2));
    expect(bodyXml(d), contains('w14:paraId'));
    change.undo();
    expect(body(d), before);
    change.redo();
    expect(para(d, 3).text, 'boY');
  });

  test('three paragraphs: the middle one whole, its properties kept', () {
    final WoDocument d = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:jc w:val="right"/></w:pPr><w:r><w:t>two</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>three</w:t></w:r></w:p><w:p><w:r><w:t>[]</w:t></w:r></w:p>');
    final WoFragment f = d.copyFragment(at(d, 0, 1), at(d, 2, 2));
    d.apply(WoInsertFragment(para(d, 3), 1, f));
    expect(<String>[for (final WoParagraph p in d.paragraphs) p.text].skip(3), <String>['[ne', 'two', 'th]']);
    expect(d.formats.paragraphFormat(para(d, 4)).alignment, 'right');
  });

  test('ending at the start of a paragraph copies the paragraph mark', () {
    final WoDocument d = doc('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>Mid</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>end</w:t></w:r></w:p>');
    final WoFragment f = d.copyFragment(at(d, 0, 0), at(d, 1, 0));
    expect((f.length, f.text), (2, 'Mid\n'));
    d.apply(WoInsertFragment(para(d, 1), 0, f));
    expect(<String>[for (final WoParagraph p in d.paragraphs) p.text], <String>['Mid', 'Mid', 'end']);
    expect(d.formats.paragraphFormat(para(d, 1)).alignment, 'center');
    expect(d.formats.paragraphFormat(para(d, 2)).alignment, isNot('center'));
  });

  test('only text and formatting are copied', () {
    final WoDocument d = doc('<w:p w14:paraId="00000001"><w:bookmarkStart w:id="0" w:name="x"/>'
        '<w:hyperlink r:id="rId9"><w:r><w:rPr><w:rStyle w:val="Em"/></w:rPr><w:t>link</w:t></w:r></w:hyperlink>'
        '<w:r><w:drawing/><w:t xml:space="preserve"> and </w:t><w:tab/></w:r><w:bookmarkEnd w:id="0"/>'
        '<w:del><w:r><w:delText>gone</w:delText></w:r></w:del></w:p>', styles: styles);
    final WoFragment f = d.copyFragment(at(d, 0, 0), at(d, 0, 11));
    expect(f.text, 'link and \t');
    final String xml = f.toXml();
    for (final String absent in <String>['bookmark', 'hyperlink', 'drawing', 'paraId', 'gone', 'rId9']) {
      expect(xml, isNot(contains(absent)), reason: absent);
    }
    expect(xml, contains('<w:t xml:space="preserve"> and </w:t>'));
  });

  test('into another document: styles by name, lists as new ones', () {
    final WoDocument a = doc('<w:p><w:pPr><w:pStyle w:val="H1"/><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>'
        '<w:r><w:rPr><w:rStyle w:val="Em"/><w:i/></w:rPr><w:t>Head</w:t></w:r></w:p><w:p/>', styles: styles);
    final WoFragment f = WoFragment.fromXml(a.copyFragment(at(a, 0, 0), at(a, 1, 0)).toXml());
    final WoDocument b = doc('<w:p><w:r><w:t>x</w:t></w:r></w:p>', styles: otherStyles);
    b.apply(WoInsertFragment(para(b, 0), 0, f));
    expect(body(b), startsWith('<w:p><w:pPr><w:pStyle w:val="berschrift1"/></w:pPr><w:r><w:rPr><w:i/></w:rPr><w:t>Head</w:t></w:r></w:p>'));
    expect(<String>[for (final WoParagraph p in b.paragraphs) p.text], <String>['Head', 'x']);
    // a list that is defined becomes a new one
    final WoDocument source = doc('<w:p><w:r><w:t>one</w:t></w:r></w:p><w:p><w:r><w:t>two</w:t></w:r></w:p>');
    source.apply(WoSetList(at(source, 0, 0), at(source, 1, 3), WoListKind.number));
    final WoFragment list = source.copyFragment(at(source, 0, 0), at(source, 1, 3));
    for (final WoFragment copy in <WoFragment>[list, WoFragment.fromXml(list.toXml())]) {
      final WoDocument c = doc('<w:p/>');
      c.apply(WoInsertFragment(para(c, 0), 0, copy));
      expect(c.listLabel(para(c, 0))!.text, '1.');
    }
    // within the same document the list stays
    a.apply(WoInsertFragment(para(a, 1), 0, a.copyFragment(at(a, 0, 0), at(a, 1, 0))));
    expect(body(a), contains('<w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:rPr><w:rStyle w:val="Em"/>'));
    expect(() => WoFragment.fromXml('<x/>'), throwsA(isA<WoDocxException>()));
  });

  test('XML of others: only what a fragment holds', () {
    WoFragment read(String content) => WoFragment.fromXml(
        '<f:fragment xmlns:f="urn:wxoffice:fragment:1" xmlns:q="$_w" xmlns:r="$woNsR">$content</f:fragment>');
    final WoFragment f = read('<q:p q:rsidR="1"><q:pPr><q:jc q:val="center"/><q:sectPr/></q:pPr><q:bookmarkStart q:id="0"/>'
        '<q:r><q:drawing/><q:t>one</q:t></q:r><q:r><q:object/></q:r><x xmlns="urn:x">no</x></q:p><q:altChunk r:id="rId1"/>');
    expect(f.text, 'one');
    final String xml = f.toXml();
    expect(xml, contains('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>one</w:t></w:r></w:p>'));
    // written and read again it is the same
    expect(WoFragment.fromXml(xml).toXml(), xml);
    for (final String bad in <String>[
      '',
      '<q:tbl><q:tr><q:tc><q:p/></q:tc></q:tr></q:tbl>',
      '<q:p/><q:tbl/><q:p/>',
      '<q:p/><q:tbl><q:tr/></q:tbl><q:p/>',
      '<q:p/><q:tbl><q:tr><q:tc><q:tbl/><q:p/></q:tc></q:tr></q:tbl><q:p/>',
      '<q:p>',
    ]) {
      expect(() => read(bad), throwsA(isA<WoDocxException>()), reason: bad);
    }
    expect(read('<q:p/><q:tbl><q:tr><q:tc><q:p><q:r><q:t>c</q:t></q:r></q:p></q:tc></q:tr></q:tbl><q:p/>').text, '\nc\n');
  });
}
