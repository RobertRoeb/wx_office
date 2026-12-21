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
  add('word/document.xml', '<w:document xmlns:w="$_w" xmlns:w14="$woNsW14" xmlns:r="$woNsR"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

WoDocument doc(String body) => WoDocument.read(_docx(body), random: Random(1));

// The body as XML, to compare states (a split may declare the w14
// namespace on the root, which stays after an undo).
String bodyXml(WoDocument d) =>
    d.package.xmlOf(d.mainPart).rootElement.childElements.singleWhere((XmlElement e) => e.name.local == 'body' && e.name.namespaceUri == _w).toXmlString();

// The runs of a paragraph as "text" or "*text" (bold).
List<String> runs(WoParagraph p) =>
    <String>[for (final WoRun r in p.runs) '${r.properties.bold == true ? '*' : ''}${r.text}'];

List<String> texts(WoDocument d) => <String>[for (final WoParagraph p in d.body.paragraphs) p.text];

const String plain = '<w:p><w:r><w:t>Hello world</w:t></w:r></w:p>';
const String mixed = '<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>bold</w:t></w:r><w:r><w:t xml:space="preserve"> plain</w:t></w:r></w:p>';

void main() {
  group('insert', () {
    test('into a run, which stays one run', () {
      final WoDocument d = doc(plain);
      final WoParagraph p = d.body.paragraphs.first;
      final WoChange c = d.apply(WoInsertText(p, 5, ', dear'));
      expect(runs(d.body.paragraphs.first), <String>['Hello, dear world']);
      expect(c.caret.offset, 11);
      expect(d.isModified, isTrue);
    });

    test('takes the formatting of the character before', () {
      final WoDocument d = doc(mixed);
      d.apply(WoInsertText(d.body.paragraphs.first, 4, 'er'));
      expect(runs(d.body.paragraphs.first), <String>['*bolder', ' plain']);
      d.apply(WoInsertText(d.body.paragraphs.first, 0, 'A '));
      expect(runs(d.body.paragraphs.first), <String>['*A bolder', ' plain']);
      d.apply(WoInsertText(d.body.paragraphs.first, 14, '!'));
      expect(runs(d.body.paragraphs.first), <String>['*A bolder', ' plain!']);
    });

    test('tabs, breaks and spaces', () {
      final WoDocument d = doc(plain);
      d.apply(WoInsertText(d.body.paragraphs.first, 5, '\t \n\f'));
      final WoParagraph p = d.body.paragraphs.first;
      expect(p.text, 'Hello\t \n\f world');
      final XmlElement run = XmlDocument.parse(bodyXml(d)).findAllElements('w:r').first;
      expect(run.childElements.map((XmlElement e) => e.name.local).toList(), <String>['t', 'tab', 't', 'br', 'br', 't']);
      expect(run.findElements('w:t').toList()[1].getAttribute('xml:space'), 'preserve');
    });

    test('into an empty paragraph: the formatting of the mark', () {
      final WoDocument d = doc('<w:p><w:pPr><w:rPr><w:b/><w:ins w:id="1" w:author="a"/></w:rPr></w:pPr></w:p>');
      d.apply(WoInsertText(d.body.paragraphs.first, 0, 'new'));
      expect(runs(d.body.paragraphs.first), <String>['*new']);
      expect(bodyXml(d), isNot(contains('<w:r><w:rPr><w:b/><w:ins')));
    });

    test('next to a drawing, which stays', () {
      final WoDocument d = doc('<w:p><w:r><w:t>a</w:t><w:drawing/><w:t>b</w:t></w:r></w:p>');
      d.apply(WoInsertText(d.body.paragraphs.first, 2, 'X'));
      expect(d.body.paragraphs.first.text, 'a${woObjectCharacter}Xb');
      expect(bodyXml(d), contains('<w:drawing/>'));
    });

    test('refuses what cannot be run text, without change', () {
      final WoDocument d = doc(plain);
      final String before = bodyXml(d);
      expect(() => d.apply(WoInsertText(d.body.paragraphs.first, 1, 'a\rb')), throwsA(isA<WoDocxException>()));
      expect(() => d.apply(WoInsertText(d.body.paragraphs.first, 1, woObjectCharacter)), throwsA(isA<WoDocxException>()));
      expect(() => d.apply(WoInsertText(d.body.paragraphs.first, 99, 'a')), throwsA(isA<WoDocxException>()));
      expect(bodyXml(d), before);
    });
  });

  group('delete', () {
    test('inside a run and across runs', () {
      final WoDocument d = doc(mixed);
      d.apply(WoDeleteText((paragraph: d.body.paragraphs.first, offset: 1), (paragraph: d.body.paragraphs.first, offset: 3)));
      expect(runs(d.body.paragraphs.first), <String>['*bd', ' plain']);
      final WoChange c = d.apply(
          WoDeleteText((paragraph: d.body.paragraphs.first, offset: 5), (paragraph: d.body.paragraphs.first, offset: 1)));
      expect(runs(d.body.paragraphs.first), <String>['*b', 'ain']);
      expect(c.caret.offset, 1);
    });

    test('a run that loses its text goes, the last one stays', () {
      final WoDocument d = doc(mixed);
      d.apply(WoDeleteText((paragraph: d.body.paragraphs.first, offset: 0), (paragraph: d.body.paragraphs.first, offset: 4)));
      expect(runs(d.body.paragraphs.first), <String>[' plain']);
      d.apply(WoDeleteText((paragraph: d.body.paragraphs.first, offset: 0), (paragraph: d.body.paragraphs.first, offset: 6)));
      expect(d.body.paragraphs.first.runs.length, 1);
      expect(d.body.paragraphs.first.text, '');
    });

    test('a drawing and a whole hyperlink', () {
      final WoDocument d = doc('<w:p><w:r><w:t>a</w:t><w:drawing/></w:r>'
          '<w:hyperlink r:id="rId7"><w:r><w:t>link</w:t></w:r></w:hyperlink><w:r><w:t>z</w:t></w:r></w:p>');
      d.apply(WoDeleteText((paragraph: d.body.paragraphs.first, offset: 1), (paragraph: d.body.paragraphs.first, offset: 6)));
      expect(d.body.paragraphs.first.text, 'az');
      expect(bodyXml(d), isNot(contains('drawing')));
      expect(bodyXml(d), isNot(contains('hyperlink')));
    });

    test('across paragraphs and a table: merged', () {
      final WoDocument d = doc('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>first</w:t></w:r></w:p>'
          '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
          '<w:p><w:pPr><w:sectPr/></w:pPr><w:r><w:rPr><w:b/></w:rPr><w:t>last</w:t></w:r></w:p><w:p><w:r><w:t>after</w:t></w:r></w:p>');
      final List<WoParagraph> ps = d.body.paragraphs.toList();
      final WoChange c = d.apply(WoDeleteText((paragraph: ps[0], offset: 3), (paragraph: ps[2], offset: 1)));
      expect(texts(d), <String>['firast', 'after']);
      expect(runs(d.body.paragraphs.first), <String>['fir', '*ast']);
      final WoParagraph merged = d.body.paragraphs.first;
      expect(merged.properties.alignment, 'center');
      expect(merged.properties.endsSection, isTrue);
      expect(d.body.blocks.whereType<WoTable>(), isEmpty);
      expect((c.caret.paragraph, c.caret.offset), (merged, 3));
    });

    test('not across containers', () {
      final WoDocument d = doc('<w:p><w:r><w:t>a</w:t></w:r></w:p>'
          '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>');
      final List<WoParagraph> ps = d.body.paragraphs.toList();
      expect(() => d.apply(WoDeleteText((paragraph: ps[0], offset: 0), (paragraph: ps[1], offset: 1))),
          throwsA(isA<WoDocxException>()));
    });
  });

  group('split', () {
    test('in the middle of a run', () {
      final WoDocument d = doc('<w:p w14:paraId="11111111"><w:pPr><w:jc w:val="right"/></w:pPr>'
          '<w:r><w:rPr><w:b/></w:rPr><w:t>Hello world</w:t></w:r></w:p>');
      final WoChange c = d.apply(WoSplitParagraph(d.body.paragraphs.first, 6));
      final List<WoParagraph> ps = d.body.paragraphs.toList();
      expect(texts(d), <String>['Hello ', 'world']);
      expect(runs(ps[1]), <String>['*world']);
      expect(ps[1].properties.alignment, 'right');
      expect(ps[0].paraId, '11111111');
      expect(woIsValidParaId(ps[1].paraId!), isTrue);
      expect(ps[1].paraId, isNot(ps[0].paraId));
      expect((c.caret.paragraph, c.caret.offset), (ps[1], 0));
      expect(c.paragraphs, ps);
    });

    test('at the start and the end', () {
      final WoDocument d = doc(plain);
      d.apply(WoSplitParagraph(d.body.paragraphs.first, 11));
      expect(texts(d), <String>['Hello world', '']);
      d.apply(WoSplitParagraph(d.body.paragraphs.first, 0));
      expect(texts(d), <String>['', 'Hello world', '']);
      // typing into the new empty paragraph
      d.apply(WoInsertText(d.body.paragraphs.last, 0, 'x'));
      expect(texts(d), <String>['', 'Hello world', 'x']);
    });

    test('inside a hyperlink, with a bookmark; the section break moves', () {
      final WoDocument d = doc('<w:p><w:pPr><w:sectPr/></w:pPr><w:r><w:t>a</w:t></w:r><w:bookmarkStart w:id="1" w:name="m"/>'
          '<w:hyperlink r:id="rId7"><w:r><w:t>link</w:t></w:r></w:hyperlink><w:bookmarkEnd w:id="1"/></w:p>');
      d.apply(WoSplitParagraph(d.body.paragraphs.first, 3));
      final List<WoParagraph> ps = d.body.paragraphs.toList();
      expect(texts(d), <String>['ali', 'nk']);
      expect(ps[0].inlines.whereType<WoHyperlink>().length, 1);
      expect(ps[1].inlines.whereType<WoHyperlink>().single.runs.single.text, 'nk');
      expect(ps[0].properties.endsSection, isFalse);
      expect(ps[1].properties.endsSection, isTrue);
      expect(bodyXml(d), contains('bookmarkStart'));
      expect(bodyXml(d), contains('bookmarkEnd'));
    });
  });

  group('undo and redo', () {
    test('give back the exact XML and the caret', () {
      final WoDocument d = doc('$mixed<w:p><w:r><w:t>second</w:t></w:r></w:p>');
      final String original = bodyXml(d);
      final WoParagraph first = d.body.paragraphs.first;
      final List<WoChange> changes = <WoChange>[];
      changes.add(d.apply(WoInsertText(first, 4, 'XY')));
      changes.add(d.apply(WoSplitParagraph(changes.last.caret.paragraph, 5)));
      final String afterSplit = bodyXml(d);
      final List<WoParagraph> ps = d.body.paragraphs.toList();
      changes.add(d.apply(WoDeleteText((paragraph: ps[1], offset: 2), (paragraph: ps[2], offset: 3))));
      final String done = bodyXml(d);
      expect(texts(d), <String>['boldX', 'Y ond']);
      for (final WoChange c in changes.reversed) {
        c.undo();
      }
      expect(bodyXml(d), original);
      expect(changes.first.caret.offset, 4);
      expect(changes.first.caret.paragraph.text, 'bold plain');
      for (final WoChange c in changes) {
        c.redo();
      }
      expect(bodyXml(d), done);
      changes.last.undo();
      expect(bodyXml(d), afterSplit);
      changes.last.redo();
      expect(texts(d), <String>['boldX', 'Y ond']);
      expect(changes.last.caret.offset, 2);
    });
  });
}
