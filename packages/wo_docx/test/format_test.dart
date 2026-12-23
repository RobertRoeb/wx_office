import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _rels = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

// A .docx in memory with a body and optional styles, theme, font table and
// settings parts.
Uint8List _docx(String body, {String? styles, String? theme, String? fonts, String? settings}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  final StringBuffer rels = StringBuffer('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
  void part(String id, String type, String name, String? xml) {
    if (xml == null) return;
    rels.write('<Relationship Id="$id" Type="$_rels/$type" Target="$name"/>');
    add('word/$name', xml);
  }

  part('rId1', 'styles', 'styles.xml', styles == null ? null : '<w:styles xmlns:w="$_w">$styles</w:styles>');
  part('rId2', 'theme', 'theme/theme1.xml', theme);
  part('rId3', 'fontTable', 'fontTable.xml', fonts == null ? null : '<w:fonts xmlns:w="$_w">$fonts</w:fonts>');
  part('rId4', 'settings', 'settings.xml', settings == null ? null : '<w:settings xmlns:w="$_w">$settings</w:settings>');
  rels.write('</Relationships>');
  add('word/_rels/document.xml.rels', rels.toString());
  add('word/document.xml', '<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

const String _theme = '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="T">'
    '<a:themeElements><a:fontScheme name="F">'
    '<a:majorFont><a:latin typeface="Cambria"/><a:ea typeface=""/></a:majorFont>'
    '<a:minorFont><a:latin typeface="Calibri"/></a:minorFont>'
    '</a:fontScheme></a:themeElements></a:theme>';

const String _styles = '<w:docDefaults>'
    '<w:rPrDefault><w:rPr><w:rFonts w:asciiTheme="minorHAnsi" w:hAnsiTheme="minorHAnsi"/>'
    '<w:kern w:val="2"/><w:sz w:val="22"/><w:lang w:val="de-DE" w:eastAsia="en-US"/></w:rPr></w:rPrDefault>'
    '<w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="259" w:lineRule="auto"/></w:pPr></w:pPrDefault>'
    '</w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/>'
    '<w:pPr><w:tabs><w:tab w:val="left" w:pos="2000"/><w:tab w:val="right" w:pos="9000"/></w:tabs></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Heading1"><w:basedOn w:val="Normal"/>'
    '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="0"/><w:ind w:left="100" w:hanging="50"/>'
    '<w:tabs><w:tab w:val="clear" w:pos="2000"/><w:tab w:val="center" w:pos="4000"/></w:tabs></w:pPr>'
    '<w:rPr><w:rFonts w:asciiTheme="majorHAnsi" w:hAnsiTheme="majorHAnsi"/><w:b/><w:sz w:val="32"/><w:color w:val="2F5496"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Quote"><w:basedOn w:val="Normal"/>'
    '<w:pPr><w:jc w:val="center"/></w:pPr><w:rPr><w:i/></w:rPr></w:style>'
    '<w:style w:type="character" w:styleId="Emphasis"><w:rPr><w:i/><w:caps/></w:rPr></w:style>'
    '<w:style w:type="character" w:styleId="Strong"><w:basedOn w:val="Emphasis"/><w:rPr><w:b/></w:rPr></w:style>';

void main() {
  test('without styles part: the defaults of Word', () {
    final WoDocument doc = WoDocument.read(_docx('<w:p><w:r><w:t>a</w:t></w:r></w:p>'));
    final WoParagraph p = doc.paragraphs.single;
    final WoRunFormat run = doc.formats.runFormat(p, p.runs.single);
    expect((run.font, run.fontSize, run.bold, run.kerning), ('Times New Roman', 20, false, false));
    final WoParagraphFormat format = doc.formats.paragraphFormat(p);
    expect((format.styleId, format.alignment, format.spaceAfter, format.lineSpacing, format.lineRule),
        (null, 'left', 0, 240, 'auto'));
    expect(format.widowControl, isTrue);
    expect(doc.formats.defaultTabStop, 720);
    expect((doc.formats.autoHyphenation, doc.formats.hyphenationZone), (false, 360));
    expect(doc.formats.compatibilityMode, 0);
    expect(run.language, isNull);
    expect(format.suppressAutoHyphens, isFalse);
  });

  test('document defaults, default style, theme fonts', () {
    final WoDocument doc = WoDocument.read(_docx('<w:p><w:r><w:t>a</w:t></w:r></w:p>',
        styles: _styles, theme: _theme, settings: '<w:defaultTabStop w:val="708"/><w:autoHyphenation/>'
            '<w:consecutiveHyphenLimit w:val="3"/><w:hyphenationZone w:val="425"/><w:doNotHyphenateCaps/>'
            '<w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" '
            'w:val="15"/></w:compat>'));
    final WoParagraph p = doc.paragraphs.single;
    final WoRunFormat run = doc.formats.runFormat(p, p.runs.single);
    expect((run.font, run.fontOther, run.fontSize, run.kern, run.kerning), ('Calibri', 'Calibri', 22, 2, true));
    final WoParagraphFormat format = doc.formats.paragraphFormat(p);
    expect((format.spaceAfter, format.lineSpacing, format.lineRule), (160, 259, 'auto'));
    // on unless switched off, also with a styles part (measured in Word)
    expect(format.widowControl, isTrue);
    expect(format.tabs.map((WoTabStop t) => (t.position, t.alignment)).toList(),
        <(int, String)>[(2000, 'left'), (9000, 'right')]);
    expect(doc.formats.defaultTabStop, 708);
    expect(doc.formats.autoHyphenation, isTrue);
    expect((doc.formats.hyphenationZone, doc.formats.consecutiveHyphenLimit, doc.formats.doNotHyphenateCaps),
        (425, 3, true));
    expect(doc.formats.compatibilityMode, 15);
    expect(run.language, 'de-DE');
    expect(doc.formats.themeFont('majorHAnsi'), 'Cambria');
    expect(doc.formats.themeFont('majorEastAsia'), isNull);
  });

  test('style chain, direct formatting, tabs cleared by a style', () {
    final WoDocument doc = WoDocument.read(_docx(
        '<w:p><w:pPr><w:pStyle w:val="Heading1"/><w:suppressAutoHyphens/><w:spacing w:after="80"/><w:ind w:firstLine="30"/></w:pPr>'
        '<w:r><w:t>a</w:t></w:r><w:r><w:rPr><w:b w:val="0"/><w:sz w:val="28"/><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/></w:rPr><w:t>b</w:t></w:r></w:p>',
        styles: _styles, theme: _theme));
    final WoParagraph p = doc.paragraphs.single;
    final WoParagraphFormat format = doc.formats.paragraphFormat(p);
    expect(format.styleId, 'Heading1');
    expect((format.spaceBefore, format.spaceAfter, format.lineSpacing), (240, 80, 259));
    expect((format.indentLeft, format.indentFirstLine), (100, 30)); // the direct w:ind wins as a whole
    expect(format.keepWithNext, isTrue);
    expect(format.suppressAutoHyphens, isTrue);
    expect(format.tabs.map((WoTabStop t) => (t.position, t.alignment)).toList(),
        <(int, String)>[(4000, 'center'), (9000, 'right')]);
    final WoRunFormat heading = doc.formats.runFormat(p, p.runs[0]);
    expect((heading.font, heading.fontSize, heading.bold, heading.color), ('Cambria', 32, true, '2F5496'));
    final WoRunFormat direct = doc.formats.runFormat(p, p.runs[1]);
    expect((direct.font, direct.fontSize, direct.bold), ('Arial', 28, false));
  });

  test('toggles of paragraph and character style cancel each other', () {
    final WoDocument doc = WoDocument.read(_docx(
        '<w:p><w:pPr><w:pStyle w:val="Quote"/></w:pPr>'
        '<w:r><w:t>a</w:t></w:r>'
        '<w:r><w:rPr><w:rStyle w:val="Emphasis"/></w:rPr><w:t>b</w:t></w:r>'
        '<w:r><w:rPr><w:rStyle w:val="Strong"/></w:rPr><w:t>c</w:t></w:r>'
        '<w:r><w:rPr><w:rStyle w:val="Emphasis"/><w:i/></w:rPr><w:t>d</w:t></w:r></w:p>',
        styles: _styles, theme: _theme));
    final WoParagraph p = doc.paragraphs.single;
    final List<WoRunFormat> runs = <WoRunFormat>[for (final WoRun r in p.runs) doc.formats.runFormat(p, r)];
    expect(doc.formats.paragraphFormat(p).alignment, 'center');
    expect(runs.map((WoRunFormat f) => (f.italic, f.bold, f.caps)).toList(), <(bool, bool, bool)>[
      (true, false, false), // Quote
      (false, false, true), // Quote italic XOR Emphasis italic
      (false, true, true), // Strong is based on Emphasis
      (true, false, true), // direct italic wins
    ]);
  });

  test('paragraph mark, font kinds, unknown style', () {
    final WoDocument doc = WoDocument.read(_docx(
        '<w:p><w:pPr><w:pStyle w:val="Missing"/><w:rPr><w:sz w:val="40"/><w:rFonts w:ascii="Aptos"/></w:rPr></w:pPr></w:p>',
        styles: _styles, theme: _theme, fonts: '<w:font w:name="Aptos"><w:family w:val="swiss"/></w:font>'));
    final WoParagraph p = doc.paragraphs.single;
    final WoRunFormat mark = doc.formats.paragraphMarkFormat(p);
    expect((mark.font, mark.fontSize, mark.fontKind), ('Aptos', 40, 'swiss'));
    expect(doc.formats.paragraphFormat(p).styleId, isNull); // falls back to Normal
    expect(doc.formats.fontKindOf('Aptos'), 'swiss');
  });
}
