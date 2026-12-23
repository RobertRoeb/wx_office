import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// A .docx built in memory with the given body and styles, so that these
// tests also run in the browser.
Uint8List _docx(String body, {String? numbering}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/>'
      '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>'
      '</Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId2" Type="$woRelNumbering" Target="numbering.xml"/></Relationships>');
  add('word/numbering.xml', '<w:numbering xmlns:w="$_w">${numbering ?? ''}</w:numbering>');
  add('word/document.xml', '<w:document xmlns:w="$_w" xmlns:w14="$woNsW14" xmlns:r="$woNsR"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

WoDocument doc(String body, String numbering) => WoDocument.read(_docx(body, numbering: numbering), random: Random(1));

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


String lvl(int i, String fmt, String text, {int start = 1}) =>
    '<w:lvl w:ilvl="$i"><w:start w:val="$start"/><w:numFmt w:val="$fmt"/><w:lvlText w:val="$text"/>'
    '<w:pPr><w:ind w:left="${720 * (i + 1)}" w:hanging="360"/></w:pPr></w:lvl>';

const String numbering = '<w:abstractNum w:abstractNumId="0">'
    '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/>'
    '<w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl>'
    '<w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%1.%2)"/></w:lvl>'
    '<w:lvl w:ilvl="2"><w:start w:val="1"/><w:numFmt w:val="lowerRoman"/><w:lvlText w:val="%3"/></w:lvl>'
    '</w:abstractNum>'
    '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/><w:lvlText w:val="\uF0B7"/>'
    '<w:rPr><w:rFonts w:ascii="Symbol" w:hAnsi="Symbol"/></w:rPr></w:lvl></w:abstractNum>'
    '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
    '<w:num w:numId="2"><w:abstractNumId w:val="0"/></w:num>'
    '<w:num w:numId="3"><w:abstractNumId w:val="0"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="5"/></w:lvlOverride></w:num>'
    '<w:num w:numId="4"><w:abstractNumId w:val="1"/></w:num>';

String item(int numId, int level) =>
    '<w:p><w:pPr><w:numPr><w:ilvl w:val="$level"/><w:numId w:val="$numId"/></w:numPr></w:pPr><w:r><w:t>x</w:t></w:r></w:p>';

void main() {
  test('labels are counted over the body', () {
    final WoDocument d = doc(
        '${item(1, 0)}${item(1, 1)}${item(1, 1)}${item(1, 2)}${item(1, 0)}${item(1, 1)}'
        '<w:p/>${item(2, 0)}${item(3, 0)}${item(3, 0)}${item(4, 0)}'
        '<w:p><w:pPr><w:numPr><w:numId w:val="0"/></w:numPr></w:pPr></w:p>',
        numbering);
    expect(<String?>[for (final WoParagraph p in d.paragraphs) d.listLabel(p)?.text],
        <String?>['1.', '1.a)', '1.b)', 'i', '2.', '2.a)', null, '3.', '5.', '6.', '\u2022', null]);
  });

  test('the level gives the indents; the symbol bullet is mapped', () {
    final WoDocument d = doc('${item(1, 0)}${item(4, 0)}', numbering);
    final WoParagraphFormat f = d.formats.paragraphFormat(d.paragraphs.first);
    expect((f.indentLeft, f.indentFirstLine), (720, -360));
    expect(d.listLabel(d.paragraphs.last)!.format.font, isNot('Symbol'));
  });

  test('labels follow edits', () {
    final WoDocument d = doc('${item(1, 0)}${item(1, 0)}', numbering);
    final WoParagraph first = d.paragraphs.first;
    d.apply(WoSplitParagraph(first, 1));
    expect(<String?>[for (final WoParagraph p in d.paragraphs) d.listLabel(p)?.text], <String?>['1.', '2.', '3.']);
  });

  test('a new part with its relationship', () {
    final WoDocument d = WoDocument.blank(random: Random(1), bare: true);
    d.package.addPart('word/numbering.xml', '<w:numbering xmlns:w="$_w"/>'.codeUnits,
        contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml');
    final String id = d.package.addRelationship(d.mainPart, woRelNumbering, 'word/numbering.xml');
    final WoDocxPackage read = WoDocxPackage.read(d.save());
    expect(read.numberingPart, 'word/numbering.xml');
    expect(id, 'rId1');
    expect(read.contentTypeOf('word/numbering.xml'), contains('numbering+xml'));
  });

  group('WoSetList', () {
    String plain(String text) => '<w:p><w:r><w:t>$text</w:t></w:r></w:p>';
    WoTextPoint at(WoDocument d, int i, int offset) => (paragraph: d.paragraphs.elementAt(i), offset: offset);
    List<String?> labels(WoDocument d) => <String?>[for (final WoParagraph p in d.paragraphs) d.listLabel(p)?.text];

    test('a new numbered list, undo, redo', () {
      final WoDocument d = WoDocument.blank(random: Random(1), bare: true);
      final WoHistory history = WoHistory(d);
      history.transact('t', () {
        history.apply(WoInsertText(d.paragraphs.first, 0, 'eins'));
        history.apply(WoSplitParagraph(d.paragraphs.first, 4));
        history.apply(WoInsertText(d.paragraphs.last, 0, 'zwei'));
        return null;
      });
      final String before = d.package.xmlOf(d.mainPart).toXmlString();
      history.transact('list', () => history.apply(WoSetList(at(d, 0, 0), at(d, 1, 2), WoListKind.number)));
      expect(labels(d), <String?>['1.', '2.']);
      final WoParagraphFormat f = d.formats.paragraphFormat(d.paragraphs.first);
      expect((f.indentLeft, f.indentFirstLine), (720, -360));
      history.undo();
      expect(labels(d), <String?>[null, null]);
      expect(d.package.xmlOf(d.mainPart).toXmlString(), before);
      history.redo();
      expect(labels(d), <String?>['1.', '2.']);
      // saved and read back: the numbering part with its relationship
      final WoDocument read = WoDocument.read(d.save());
      expect(labels(read), <String?>['1.', '2.']);
    });

    test('bullets; continue the list above; off', () {
      final WoDocument d = doc('${plain('a')}${plain('b')}${plain('c')}<w:tbl/>${plain('d')}', numbering);
      d.apply(WoSetList(at(d, 0, 0), at(d, 0, 1), WoListKind.bullet));
      d.apply(WoSetList(at(d, 1, 0), at(d, 2, 1), WoListKind.bullet));
      expect(labels(d).take(3), <String?>['\u2022', '\u2022', '\u2022']);
      expect(<int>{for (int i = 0; i < 3; i++) d.formats.listOf(d.paragraphs.elementAt(i))!.numId}.length, 1);
      // after a table: a new list of numbers
      d.apply(WoSetList(at(d, 0, 0), at(d, 0, 1), WoListKind.number));
      d.apply(WoSetList(at(d, 3, 0), at(d, 3, 1), WoListKind.number));
      expect(labels(d), <String?>['1.', '\u2022', '\u2022', '1.']);
      d.apply(WoSetList(at(d, 0, 0), at(d, 3, 1), null));
      expect(labels(d), <String?>[null, null, null, null]);
      expect(d.package.xmlOf(d.mainPart).toXmlString(), isNot(contains('numPr')));
    });

    test('the indent buttons change the level: 3a. below 3., then 4.', () {
      final WoDocument d = WoDocument.blank(random: Random(1), bare: true);
      final WoHistory history = WoHistory(d);
      history.transact('t', () {
        history.apply(WoInsertText(d.paragraphs.first, 0, 'x'));
        for (int i = 0; i < 5; i++) {
          history.apply(WoSplitParagraph(d.paragraphs.last, 1));
          history.apply(WoInsertText(d.paragraphs.last, 0, 'x'));
        }
        return null;
      });
      history.transact('list', () => history.apply(WoSetList(at(d, 0, 0), at(d, 5, 1), WoListKind.number)));
      void indent(int from, int to, int steps) => history.transact('indent',
          () => history.apply(WoFormatParagraphs(at(d, from, 0), at(d, to, 1), WoParagraphSettings(indentSteps: steps))));
      indent(3, 4, 1);
      expect(labels(d), <String?>['1.', '2.', '3.', '3a.', '3b.', '4.']);
      WoParagraphFormat f = d.formats.paragraphFormat(d.paragraphs.elementAt(3));
      expect((f.indentLeft, f.indentFirstLine), (1440, -540));
      indent(4, 4, 1);
      expect(labels(d), <String?>['1.', '2.', '3.', '3a.', 'i.', '4.']);
      expect(labels(WoDocument.read(d.save())), <String?>['1.', '2.', '3.', '3a.', 'i.', '4.']);
      history.undo();
      indent(3, 4, -1);
      expect(labels(d), <String?>['1.', '2.', '3.', '4.', '5.', '6.']);
      // level 0 is the lowest; a direct indent goes
      history.transact('left', () =>
          history.apply(WoFormatParagraphs(at(d, 3, 0), at(d, 3, 1), const WoParagraphSettings(indentLeft: 1440))));
      indent(3, 3, -1);
      f = d.formats.paragraphFormat(d.paragraphs.elementAt(3));
      expect((f.indentLeft, f.indentFirstLine), (720, -360));
      expect(labels(d)[3], '4.');
    });

    test('a list with one level is indented', () {
      final WoDocument d = doc(item(4, 0), numbering);
      d.apply(WoFormatParagraphs(at(d, 0, 0), at(d, 0, 1), const WoParagraphSettings(indentSteps: 1)));
      expect(d.formats.listOf(d.paragraphs.first)!.level, 0);
      expect(d.formats.paragraphFormat(d.paragraphs.first).indentLeft, 720);
    });

    test('a list of the style is switched off with numId 0; the last paragraph at offset 0 stays', () {
      final WoDocument d = doc('${item(1, 0)}${item(1, 1)}', numbering);
      d.apply(WoSetList(at(d, 0, 0), at(d, 1, 0), WoListKind.bullet));
      expect(labels(d), <String?>['\u2022', '1.a)']);
    });
  });
}
