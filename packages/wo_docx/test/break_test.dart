import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

WoDocument _doc(String body) {
  final WoDocument d = WoDocument.blank(bare: true);
  d.package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>'));
  return WoDocument.fromPackage(d.package);
}

String _xml(WoDocument d) {
  final String xml = d.package.xmlOf('word/document.xml').toXmlString();
  return xml
      .substring(xml.indexOf('<w:body>') + 8, xml.indexOf('</w:body>'))
      .replaceAll(RegExp(r' \w+:paraId="\w+"'), '');
}

const String _centre = '<w:pPr><w:jc w:val="center"/></w:pPr>';
String _p(String text) => '<w:p>$_centre<w:r><w:t>$text</w:t></w:r></w:p>';
const String _sect = '<w:sectPr><w:headerReference w:type="default"/><w:pgSz w:w="11906" w:h="6000"/>'
    '<w:pgNumType w:fmt="lowerRoman" w:start="3"/><w:cols w:space="720"/></w:sectPr>';

void main() {
  test('a page break has a paragraph of its own', () {
    const String br = '<w:p><w:r><w:br w:type="page"/></w:r></w:p>';
    for (final (int offset, String expected) in <(int, String)>[
      (2, '${_p('He')}$br${_p('llo')}'),
      (0, '$br${_p('Hello')}'),
      (5, '${_p('Hello')}$br<w:p>$_centre</w:p>'),
    ]) {
      final WoDocument d = _doc('${_p('Hello')}$_sect');
      final String before = _xml(d);
      final WoChange c = d.apply(WoInsertBreak.page(d.paragraphs.first, offset));
      expect(_xml(d), '$expected$_sect');
      expect(c.caret.paragraph, d.paragraphs.last);
      expect(c.caret.offset, 0);
      c.undo();
      expect(_xml(d), before);
      expect(c.caret.offset, offset);
      c.redo();
      expect(_xml(d), '$expected$_sect');
    }
  });

  test('section breaks', () {
    final WoDocument d = _doc('${_p('Hello')}$_sect');
    final WoChange c = d.apply(WoInsertBreak.section(d.paragraphs.first, 2));
    d.apply(WoContinueSection(1, startType: 'continuous', caret: c.caret));
    expect(
        _xml(d),
        '<w:p><w:pPr><w:jc w:val="center"/>$_sect</w:pPr><w:r><w:t>He</w:t></w:r></w:p>${_p('llo')}'
        '<w:sectPr><w:type w:val="continuous"/><w:pgSz w:w="11906" w:h="6000"/>'
        '<w:pgNumType w:fmt="lowerRoman"/><w:cols w:space="720"/></w:sectPr>');
    expect(d.sections, hasLength(2));
    // the break in the last paragraph of the first section
    d.apply(WoInsertBreak.section(d.paragraphs.first, 0));
    expect(d.sections, hasLength(3));
    expect(<String>[for (final WoParagraph p in d.paragraphs) p.text], <String>['', 'He', 'llo']);
    expect(() => d.apply(WoContinueSection(0, startType: 'continuous', caret: c.caret)), throwsA(isA<WoDocxException>()));
  });

  test('not in tables', () {
    final WoDocument d = _doc('<w:tbl><w:tr><w:tc>${_p('a')}</w:tc></w:tr></w:tbl>${_p('b')}');
    expect(() => d.apply(WoInsertBreak.page(d.paragraphs.first, 0)), throwsA(isA<WoDocxException>()));
  });

  test('a column break is a character', () {
    final WoDocument d = _doc('${_p('ab')}$_sect');
    d.apply(WoInsertText(d.paragraphs.first, 1, '\x0E'));
    expect(_xml(d), contains('<w:br w:type="column"/>'));
    expect(d.paragraphs.first.text, 'a\x0Eb');
  });

  test('columns', () {
    final WoDocument d = _doc('${_p('ab')}$_sect');
    WoSectionProperties section() => d.sections.last.properties;
    expect(section().columnsIn(9000), <({int x, int width})>[(x: 0, width: 9000)]);
    final WoTextPoint caret = (paragraph: d.paragraphs.first, offset: 0);
    final WoChange c = d.apply(WoSetPageSetup(0, const WoPageSetup(columns: 3), caret: caret));
    expect(section().columns, 3);
    expect(section().pageWidth, 11906);
    expect(section().columnsIn(9000),
        <({int x, int width})>[(x: 0, width: 2520), (x: 3240, width: 2520), (x: 6480, width: 2520)]);
    c.undo();
    expect(section().columns, 1);

    final WoDocument unequal = _doc('${_p('ab')}<w:sectPr><w:cols w:num="2" w:sep="1" w:equalWidth="0">'
        '<w:col w:w="2000" w:space="500"/><w:col w:w="6500"/></w:cols></w:sectPr>');
    final WoSectionProperties s = unequal.sections.last.properties;
    expect(s.columns, 2);
    expect(s.columnSeparator, isTrue);
    expect(s.columnsIn(9000), <({int x, int width})>[(x: 0, width: 2000), (x: 2500, width: 6500)]);
  });
}
