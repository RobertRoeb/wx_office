// Tables of contents: options, entries, updating, removing, undo.

import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String numbering = '<w:numbering xmlns:w="$woNsW"><w:abstractNum w:abstractNumId="0">'
    '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>'
    '<w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1.%2"/></w:lvl>'
    '<w:lvl w:ilvl="2"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:suff w:val="space"/><w:lvlText w:val="%3)"/></w:lvl>'
    '</w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering>';

const String heads = '<w:style w:type="paragraph" w:styleId="H1"><w:name w:val="heading 1"/><w:pPr><w:outlineLvl w:val="0"/></w:pPr>'
    '<w:rPr><w:b/><w:color w:val="2F5496"/><w:sz w:val="32"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="H2"><w:name w:val="heading 2"/><w:pPr><w:outlineLvl w:val="1"/></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="H4"><w:name w:val="heading 4"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Own"><w:name w:val="Own Style"/><w:pPr><w:outlineLvl w:val="0"/></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Cap"><w:name w:val="Figure Title"/></w:style>';

/// A document with [body], heading styles and a numbering.
WoDocument doc(String body, {String styles = ''}) {
  final Archive archive = Archive();
  for (final ArchiveFile f in ZipDecoder().decodeBytes(WoDocument.blank(random: Random(1)).save())) {
    String text = utf8.decode(f.content as List<int>);
    if (f.name == 'word/document.xml') text = text.replaceFirst(RegExp(r'<w:p( [^>]*)?/>'), body);
    if (f.name == 'word/styles.xml') text = text.replaceFirst('</w:styles>', '$heads$styles</w:styles>');
    if (f.name == 'word/_rels/document.xml.rels') {
      text = text.replaceFirst('</Relationships>',
          '<Relationship Id="rId99" Type="$woRelNumbering" Target="numbering.xml"/></Relationships>');
    }
    archive.addFile(ArchiveFile.string(f.name, text));
  }
  archive.addFile(ArchiveFile.string('word/numbering.xml', numbering));
  return WoDocument.read(ZipEncoder().encodeBytes(archive), random: Random(1));
}

String r(String text, [String rPr = '']) =>
    '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}<w:t xml:space="preserve">$text</w:t></w:r>';
String p(String content, {String style = '', String pPr = ''}) =>
    '<w:p><w:pPr>${style.isEmpty ? '' : '<w:pStyle w:val="$style"/>'}$pPr</w:pPr>${content.startsWith('<') ? content : r(content)}</w:p>';
String mark(String type) => '<w:r><w:fldChar w:fldCharType="$type"/></w:r>';
String begin(String code) => '${mark('begin')}<w:r><w:instrText xml:space="preserve"> $code </w:instrText></w:r>${mark('separate')}';
String toc(String code) => p('${begin(code)}${r('old')}${mark('end')}');
String num(int level) => '<w:numPr><w:ilvl w:val="$level"/><w:numId w:val="1"/></w:numPr>';

String xml(WoDocument d) => d.package.xmlOf(d.mainPart).toXmlString();
WoTableOfContents only(WoDocument d) => d.tablesOfContents.single;
List<String> texts(WoDocument d) => <String>[for (final WoParagraph p in only(d).paragraphs) p.text];

/// Updates the only table; the page of a heading is the length of its text.
WoChange update(WoDocument d, {WoTextPoint? caret}) => d.apply(
    WoUpdateTableOfContents(only(d), pageText: (WoTextPoint h) => '${h.paragraph.text.length}', caret: caret));

void main() {
  test('the options of the instruction', () {
    WoTocOptions o = WoTocOptions.parse(r'TOC \o "1-3" \h \z \u');
    expect((o.firstLevel, o.lastLevel, o.headings, o.outlineLevels, o.links, o.isSupported), (1, 3, true, true, true, true));
    expect(o.hasPageNumber(1), isTrue);
    o = WoTocOptions.parse(r'TOC \t "Title;1;Own Style,3" \n 2-3 \p "-"');
    expect(o.styles, <String, int>{'title': 1, 'own style': 3});
    expect((o.headings, o.separator, o.hasPageNumber(1), o.hasPageNumber(2)), (false, '-', true, false));
    o = WoTocOptions.parse(r'TOC \n \h \o');
    expect((o.firstLevel, o.lastLevel, o.links, o.hasPageNumber(1)), (1, 9, true, false));
    expect(WoTocOptions.parse('TOC').headings, isTrue);
    expect(WoTocOptions.parse(r'TOC \h \z \c "Figure"').isSupported, isFalse);
    expect(WoTocOptions.instruction(), r'TOC \o "1-3" \h \z \u');
    expect(WoTocOptions.instruction(levels: 2, links: false, pageNumbers: false), r'TOC \o "1-2" \n \z \u');
  });

  test('which paragraphs are listed', () {
    final String body = '${p('One', style: 'H1')}${p('Two', style: 'H2')}${p('Four', style: 'H4')}${p('Own', style: 'Own')}'
        '${p('Title', style: 'Cap')}${p('Direct', pPr: '<w:outlineLvl w:val="1"/>')}${p('  ', style: 'H1')}${p('text')}'
        '<w:tbl><w:tblGrid><w:gridCol w:w="5000"/></w:tblGrid><w:tr><w:tc>${p('Cell', style: 'H1')}</w:tc></w:tr></w:tbl>';
    List<String> listed(String code) {
      final WoDocument d = doc(toc(code) + body);
      update(d);
      return <String>[for (final String t in texts(d)) t.split('\t').first]..removeLast();
    }

    expect(listed(r'TOC \o "1-3"'), <String>['One', 'Two', 'Own', 'Cell']);
    expect(listed(r'TOC \o "1-3" \u'), <String>['One', 'Two', 'Own', 'Direct', 'Cell']);
    expect(listed(r'TOC \o "2-4"'), <String>['Two', 'Four']);
    expect(listed(r'TOC \u'), <String>['One', 'Two', 'Four', 'Own', 'Direct', 'Cell']);
    expect(listed(r'TOC \t "Figure Title,2"'), <String>['Title']);
  });

  test('the text of an entry', () {
    const String br = '<w:r><w:br/></w:r>';
    final WoDocument d = doc(toc(r'TOC \o "1-3"') +
        p('${r('  a ')}${r('b', '<w:b/>')}${r('i', '<w:i/>')}${r('no', '<w:vanish/>')}${r('red', '<w:color w:val="FF0000"/>')}'
            '$br${r('c')}<w:r><w:softHyphen/><w:noBreakHyphen/></w:r>${r('z ')}', style: 'H1') +
        p('<w:r><w:br w:type="page"/><w:t>After</w:t></w:r>', style: 'H2') +
        p('Numbered', style: 'H1', pPr: num(0)) + p('Sub', style: 'H2', pPr: num(1)) + p('Space', style: 'H2', pPr: num(2)));
    update(d);
    expect(texts(d), <String>['a bired c\u2011z\t17', 'After\t6', '1.\tNumbered\t8', '1.1\tSub\t3', '1) Space\t5', '']);
    final String all = xml(d);
    // bold comes from the style, italic does not; without links also colour
    final String entry = all.substring(0, all.indexOf('After'));
    expect(entry, contains('<w:rPr><w:i/><w:noProof/></w:rPr><w:t>i</w:t>'));
    expect(entry, contains('<w:color w:val="FF0000"/>'));
    expect(RegExp('<w:b/>').allMatches(entry).length, 0);
    expect(all, contains('<w:pStyle w:val="TOC1"/><w:tabs><w:tab w:val="left" w:pos="480"/>'
        '<w:tab w:val="right" w:leader="dot" w:pos="9016"/></w:tabs>'));
    expect(all, contains('<w:pStyle w:val="TOC2"/><w:tabs><w:tab w:val="left" w:pos="960"/>'));
    // the page break stays before the bookmark
    expect(all, contains(RegExp(r'<w:r><w:br w:type="page"/></w:r><w:bookmarkStart [^>]*/><w:r><w:t>After</w:t></w:r><w:bookmarkEnd')));
  });

  test('the tab stop after a number is that of Word', () {
    // measured in Word for Mac, in all font sizes
    for (final (int level, String label, int position) in <(int, String, int)>[
      (1, 'iiii', 480), (1, 'iiiii', 720), (1, 'iiiiiiii', 720), (1, 'W', 480), (1, 'WW', 720), (1, 'WWW', 960),
      (1, '1.', 480), (1, '10.', 720), (1, '100.', 720), (1, '1.1', 720), (1, '1.1.1', 960), (1, '10.10.10', 1200), //
      (1, 'With', 960), (2, '1', 720), (2, '1.1', 960), (2, '1.1.', 960), (2, '10.10', 1200), (3, '1', 960),
      (3, '1.1.1', 1440), (3, '1.1.1.', 1440), (3, '10.10.10', 1680), (3, 'iiiiii', 1200),
    ]) {
      final WoDocument d = doc(toc(r'TOC \o "1-9"') +
          p('${r(label)}<w:r><w:tab/></w:r>${r('x')}', pPr: '<w:pStyle w:val="${level == 1 ? 'H1' : level == 2 ? 'H2' : 'L3'}"/>'),
          styles: '<w:style w:type="paragraph" w:styleId="L3"><w:name w:val="L3"/><w:pPr><w:outlineLvl w:val="2"/></w:pPr></w:style>');
      update(d);
      expect(d.formats.paragraphFormat(only(d).paragraphs.first).tabs.first.position, position, reason: '$level $label');
    }
  });

  test('tab stops of the style are used', () {
    String style(String tabs) =>
        '<w:style w:type="paragraph" w:styleId="TOC1"><w:name w:val="toc 1"/><w:pPr><w:tabs>$tabs</w:tabs></w:pPr></w:style>';
    String tabs(String own) {
      final WoDocument d = doc(toc('TOC') + p('Text', style: 'H1', pPr: num(0)), styles: style(own));
      update(d);
      return RegExp('<w:pStyle w:val="TOC1"/>(<w:tabs>.*?</w:tabs>)?').firstMatch(xml(d))!.group(1) ?? '';
    }

    expect(tabs('<w:tab w:val="right" w:pos="8000"/>'), '<w:tabs><w:tab w:val="left" w:pos="480"/></w:tabs>');
    expect(tabs('<w:tab w:val="left" w:pos="400"/><w:tab w:val="right" w:pos="8000"/>'), '');
  });

  test('links are entries in black, the bookmarks are kept', () {
    final WoDocument d = doc(toc(r'TOC \o "1-3" \h') + p('One', style: 'H1') + p('Two', style: 'H2'));
    final List<WoParagraph> before = d.paragraphs.toList();
    update(d);
    // the headings are still the same paragraphs
    expect(d.paragraphs.toList().sublist(3), before.sublist(1));
    final WoHyperlink link = only(d).paragraphs.first.inlines.whereType<WoHyperlink>().single;
    expect(link.anchor, matches(r'^_Toc\d{9}$'));
    expect(d.linkTargetAt((paragraph: only(d).paragraphs[1], offset: 2)), (paragraph: before.last, offset: 0));
    expect(d.linkTargetAt((paragraph: before.last, offset: 0)), isNull);
    final WoRunFormat format = d.formats.runFormat(only(d).paragraphs.first, link.runs.first);
    expect((format.color, format.underline), (null, null));
    expect(only(d).pageNumbers.map((WoTocPageNumber n) => (n.heading!.paragraph.text, n.text)), <(String, String)>[('One', '3'), ('Two', '3')]);
    final String once = xml(d).replaceAll(RegExp('w14:paraId="[^"]*"'), '');
    update(d);
    expect(xml(d).replaceAll(RegExp('w14:paraId="[^"]*"'), ''), once);
  });

  test('what is around the field stays', () {
    final WoDocument d = doc('${p('${r('before ')}${begin('TOC')}${r('old')}')}${p('old two')}'
        '${p('${r('old three')}${mark('end')}${r(' after')}')}${p('One', style: 'H1')}');
    update(d);
    expect(d.paragraphs.map((WoParagraph p) => p.text), <String>['before ', 'One\t3', ' after', 'One']);
    d.apply(WoRemoveTableOfContents(only(d)));
    expect(d.paragraphs.map((WoParagraph p) => p.text), <String>['before  after', 'One']);
  });

  test('no headings', () {
    final WoDocument d = doc(toc(r'TOC \o "1-3"') + p('text'));
    update(d);
    expect(texts(d), <String>[woNoTocEntries]);
    d.apply(WoInsertText(d.paragraphs.last, 0, 'x'));
    d.apply(WoSetParagraphStyle((paragraph: d.paragraphs.last, offset: 0), (paragraph: d.paragraphs.last, offset: 0), 'heading 1'));
    update(d);
    expect(texts(d), <String>['xtext\t5', '']);
  });

  test('only the page numbers', () {
    final WoDocument d = doc(toc(r'TOC \o "1-3" \h') + p('One', style: 'H1') + p('Two', style: 'H2'));
    update(d);
    d.apply(WoInsertText(only(d).paragraphs.first, 0, 'My '));
    final String before = xml(d);
    final WoTextPoint caret = (paragraph: only(d).paragraphs.first, offset: 2);
    final WoChange c = d.apply(WoUpdateTocPageNumbers(only(d), (WoTextPoint h) => h.paragraph.text == 'One' ? 'xii' : null, caret: caret));
    expect(texts(d), <String>['My One\txii', 'Two\t3', '']);
    expect(xml(d).replaceFirst('xii', '3'), before);
    expect((c.caret.paragraph.text, c.caret.offset), ('My One\txii', 2));
    c.undo();
    expect(xml(d), before);
    expect(c.caret, caret);
  });

  test('a table of figures gets only new page numbers', () {
    final WoDocument d = doc(p('${begin(r'TOC \h \c "Figure"')}${r('Fig 1 ')}${begin('PAGEREF _Toc1')}${r('9')}${r('9')}${mark('end')}${mark('end')}') +
        p('<w:bookmarkStart w:id="0" w:name="_Toc1"/>${r('Fig')}<w:bookmarkEnd w:id="0"/>'));
    expect(() => update(d), throwsA(isA<WoDocxException>()));
    d.apply(WoUpdateTocPageNumbers(only(d), (WoTextPoint h) => '12'));
    expect(texts(d), <String>['Fig 1 12']);
  });

  test('insert, update, remove and undo', () {
    for (final int offset in <int>[0, 2, 4]) {
      final WoDocument d = doc(p('text') + p('One', style: 'H1') + p('<w:r><w:br w:type="page"/><w:t>Two</w:t></w:r>', style: 'H1'));
      final List<String> states = <String>[xml(d)];
      final List<WoChange> changes = <WoChange>[];
      void apply(WoEdit edit) {
        changes.add(d.apply(edit));
        states.add(xml(d));
      }

      final WoParagraph first = d.paragraphs.first;
      apply(WoInsertTableOfContents(first, offset, instruction: WoTocOptions.instruction(), title: 'Contents'));
      expect(changes.last.caret.paragraph.text, 'One\t1');
      expect(d.paragraphs.map((WoParagraph p) => p.text), <String>[
        if (offset > 0) 'text'.substring(0, offset), 'Contents', 'One\t1', 'Two\t1', '', 'text'.substring(offset), 'One', '\fTwo', //
      ]);
      expect(d.body.blocks.whereType<WoContentControl>().single.gallery, 'Table of Contents');
      expect(d.tableOfContentsAt(d.paragraphs.elementAt(offset > 0 ? 1 : 0)), isNotNull);
      apply(WoInsertText(d.paragraphs.last, 0, 'New '));
      apply(WoUpdateTableOfContents(only(d), caret: (paragraph: d.paragraphs.last, offset: 2)));
      expect(changes.last.caret, (paragraph: d.paragraphs.last, offset: 2));
      expect(texts(d), <String>['One\t1', 'New Two\t1', '']);
      apply(WoRemoveTableOfContents(only(d), caret: (paragraph: only(d).paragraphs.first, offset: 0)));
      expect(d.tablesOfContents, isEmpty);
      expect(changes.last.caret.paragraph.text, 'text'.substring(offset));
      for (int i = changes.length - 1; i >= 0; i--) {
        changes[i].undo();
        expect(xml(d), states[i]);
      }
      expect(d.paragraphs.first, first);
      for (int i = 0; i < changes.length; i++) {
        changes[i].redo();
        expect(xml(d), states[i + 1]);
      }
      expect(WoDocument.read(d.save()).text, d.text);
    }
  });

  test('styles are added with the definitions of Word', () {
    final WoDocument d = doc(p('One', style: 'H1'));
    d.apply(WoInsertTableOfContents(d.paragraphs.first, 0, instruction: WoTocOptions.instruction(), title: 'Contents'));
    final String styles = d.package.xmlOf(d.package.stylesPart!).toXmlString();
    expect(styles, contains('<w:name w:val="toc 1"/>'));
    expect(styles, contains('<w:name w:val="TOC Heading"/>'));
    expect(styles, contains('<w:name w:val="Hyperlink"/>'));
    expect(() => d.apply(WoInsertTableOfContents(d.paragraphs.first, 0, instruction: 'TOC')), throwsA(isA<WoDocxException>()));
    // the title is no entry
    update(d);
    expect(texts(d), <String>['One\t3', '']);
  });
}
