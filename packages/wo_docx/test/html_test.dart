// Fragments to and from HTML.

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

void main() {
  // The paragraphs and tables of a fragment as short text: the XML without
  // what is the same everywhere.
  Future<String> xml(String html) async {
    final String? text = (await woFragmentFromHtml(html))?.toXml();
    if (text == null) return 'null';
    return text
        .replaceAll(RegExp(r'^<wo:fragment[^>]*>|</wo:fragment>$'), '')
        .replaceAll(' xml:space="preserve"', '')
        .replaceAllMapped(RegExp('<(/?)(w|wo):'), (Match m) => '<${m.group(1)}')
        .replaceAll(' w:', ' ');
  }

  // Pastes HTML into a new document.
  Future<WoDocument> pasted(String html) async {
    final WoDocument document = WoDocument.blank();
    document.apply(WoInsertFragment(document.paragraphs.first, 0, (await woFragmentFromHtml(html))!));
    return WoDocument.read(document.save());
  }

  group('reading', () {
    test('text and white space', () async {
      expect(await xml('  a\n  <b>b </b> c  '), '<p><r><t>a </t></r><r><rPr><b/><bCs/></rPr><t>b </t></r><r><t>c</t></r></p>');
      expect(await xml('<p>a</p>\n<p>b<br>c<br></p><div><br></div>d'),
          '<p><r><t>a</t></r></p><p><r><t>b</t><br/><t>c</t></r></p><p/><p><r><t>d</t></r></p>');
      expect(await xml('a &nbsp;b&nbsp;c'), '<p><r><t>a  b\u00A0c</t></r></p>');
      expect(await xml('<pre>a  b\n\tc\n</pre>'), contains('<t>a  b</t><br/><tab/><t>c</t></r></p>'));
      expect(await xml('a&lt;b&amp;\u0001\uFFFFc'), '<p><r><t>a&lt;b&amp;c</t></r></p>');
      expect(await xml('<img src="x.png"><script>1</script> <p style="display:none">x</p>'), 'null');
      expect(await xml(''), 'null');
    });

    test('character formatting', () async {
      expect(await xml('<i>a</i><u>b</u><s>c</s>x<sup style="font-size:9px">2</sup><sub>3</sub>'),
          '<p><r><rPr><i/><iCs/></rPr><t>a</t></r><r><rPr><u val="single"/></rPr><t>b</t></r>'
          '<r><rPr><strike/></rPr><t>c</t></r><r><t>x</t></r><r><rPr><vertAlign val="superscript"/></rPr><t>2</t></r>'
          '<r><rPr><vertAlign val="subscript"/></rPr><t>3</t></r></p>');
      expect(await xml('<span style="font-family: &quot;Open Sans&quot;, sans-serif; font-size: 16px; color: rgb(255, 0, 0); '
          'background-color: #ff0; font-weight: 700; text-decoration: underline line-through">a</span>'),
          '<p><r><rPr><rFonts ascii="Open Sans" hAnsi="Open Sans" cs="Open Sans"/><b/><bCs/><strike/><color val="FF0000"/>'
          '<sz val="24"/><szCs val="24"/><u val="single"/><shd val="clear" color="auto" fill="FFFF00"/></rPr><t>a</t></r></p>');
      // what browsers always write says nothing
      expect(await xml('<span style="color: rgb(0, 0, 0); font-family: system-ui; font-weight: 400; background-color: rgb(255, 255, 255); '
          'text-decoration-line: none">a</span>'), '<p><r><t>a</t></r></p>');
      // Google Docs
      expect(await xml('<b style="font-weight:normal;" id="docs-internal-guid-1"><span style="font-weight:700;white-space:pre-wrap">a  b</span></b>'),
          '<p><r><rPr><b/><bCs/></rPr><t>a  b</t></r></p>');
      expect(await xml('<font face="Arial, sans-serif" size="5" color="#00f">a</font>'),
          '<p><r><rPr><rFonts ascii="Arial" hAnsi="Arial" cs="Arial"/><color val="0000FF"/><sz val="36"/><szCs val="36"/></rPr><t>a</t></r></p>');
      // white text without its background would not be seen
      expect(await xml('<span style="color:white">a</span>'), '<p><r><t>a</t></r></p>');
      expect(await xml('<div style="background:#222"><span style="color:white">a</span></div>'), contains('<color val="FFFFFF"/>'));
    });

    test('style sheets', () async {
      expect(await xml('<style><!-- /* x */ @page { size: 1cm; } p.a, .b { color: red; } p.a { font: italic 12.0px Times; }\n'
          '@media print { p { color: blue } } a:link { color: green } --></style>'
          '<p class="a">1</p><p class="b">2</p><p>3</p>'),
          '<p><r><rPr><rFonts ascii="Times New Roman" hAnsi="Times New Roman" cs="Times New Roman"/><i/><iCs/><color val="FF0000"/><sz val="18"/><szCs val="18"/></rPr>'
          '<t>1</t></r></p><p><r><rPr><color val="FF0000"/></rPr><t>2</t></r></p><p><r><t>3</t></r></p>');
      // the text system of macOS: points as px
      expect(await xml('<html><head><meta name="Generator" content="Cocoa HTML Writer"><meta name="x" content="Cocoa HTML Writer">'
          '<style>p.p1 {margin: 0.0px 0.0px 0.0px 0.0px; font: 12.0px Helvetica}</style></head>'
          '<body><p class="p1">a<span class="Apple-converted-space">&nbsp; </span>b</p></body></html>'),
          contains('<sz val="24"/><szCs val="24"/></rPr><t>a  b</t></r></p>'));
    });

    test('paragraphs', () async {
      expect(await xml('<p align="center">a</p><p style="margin:0 0 8pt 36pt;text-indent:-18pt;text-align:justify;line-height:150%">b</p>'),
          '<p><pPr><jc val="center"/></pPr><r><t>a</t></r></p>'
          '<p><pPr><spacing before="0" after="160" line="360" lineRule="auto"/><ind left="720" hanging="360"/><jc val="both"/></pPr>'
          '<r><t>b</t></r></p><p/>');
      expect(await xml('<style>p { text-align: left }</style><p align="right">a</p>x'),
          '<p><pPr><jc val="right"/></pPr><r><t>a</t></r></p><p><r><t>x</t></r></p>');
      expect(await xml('<blockquote>a<p>b</p></blockquote>c'),
          '<p><pPr><ind left="720" right="720"/></pPr><r><t>a</t></r></p>'
          '<p><pPr><ind left="720" right="720"/></pPr><r><t>b</t></r></p><p><r><t>c</t></r></p>');
      // only a part of the paragraph was copied
      expect(await xml('<html><body><p align=center><!--StartFragment--><span>a</span><!--EndFragment--></p></body></html>'),
          '<p><pPr><jc val="center"/></pPr><r><t>a</t></r></p>');
      expect(await xml('<!--StartFragment--><span> a </span><!--EndFragment-->\n'), '<p><r><t> a </t></r></p>');
      expect(await xml('<!--StartFragment-->\n <p> a </p>\n<!--EndFragment-->'), '<p><r><t>a</t></r></p>');
    });

    test('headings take the formatting of the style', () async {
      expect(await xml('<h2 style="font-size:24px;color:rgb(0,0,0);font-weight:600">a <em style="color:red">b</em></h2>'),
          '<style key="paragraph:heading 2" name="heading 2"/><p><pPr><pStyle val="heading 2"/></pPr><r><t>a </t></r>'
          '<r><rPr><i/><iCs/><color val="FF0000"/></rPr><t>b</t></r></p><p/>');
      final WoDocument document = await pasted('<h1>One</h1><h4>Four</h4><p>Text</p>');
      expect(document.paragraphs.map(document.formats.paragraphStyleName), <String>['heading 1', 'heading 4', 'Normal']);
      expect(document.formats.runFormat(document.paragraphs.elementAt(1), document.paragraphs.elementAt(1).runs.first).italic, isTrue);
    });

    test('lists', () async {
      final WoDocument document = await pasted('<ol><li>one</li><li><p>two</p><p>more</p><ol><li>deep</li></ol></li><li>three'
          '<ul><li>dot</li></ul></li></ol><p>x</p><ul><li>a</li></ul>');
      String label(WoParagraph p) => '${p.document.listLabel(p)?.text ?? '-'} ${p.text}';
      expect(document.paragraphs.map(label),
          <String>['1. one', '2. two', '- more', '2a. deep', '3. three', 'o dot', '- x', '\u2022 a', '- ']);
      expect(document.formats.paragraphFormat(document.paragraphs.elementAt(2)).indentLeft, 720);
      // LibreOffice
      final WoDocument other = await pasted('<ol><li><p>a</p></li></ol><ul><ul><li><p>b</p></li></ul></ul><ol start="2"><li><p>c</p></li></ol>');
      expect(other.paragraphs.map(label), <String>['1. a', 'o b', '2. c', '- ']);
    });

    test('Word', () async {
      const String word = '''
<html xmlns:o="urn:schemas-microsoft-com:office:office" xmlns:w="urn:schemas-microsoft-com:office:word">
<head><meta name=Generator content="Microsoft Word 15"><!--[if gte mso 9]><xml><w:WordDocument></w:WordDocument></xml><![endif]-->
<style><!-- /* Font Definitions */ @font-face {font-family:Wingdings; panose-1:5 0 0 0;}
 p.MsoNormal, li.MsoNormal, div.MsoNormal {mso-style-parent:""; margin-top:0cm; margin-bottom:8.0pt; line-height:107%;
 font-size:11.0pt; font-family:"Calibri",sans-serif; mso-fareast-language:EN-US;}
 p.MsoListParagraph {margin-left:36.0pt;} @list l0 {mso-list-id:1;} @list l0:level1 {mso-level-text:x;} --></style></head>
<body lang=DE><!--StartFragment-->
<p class=MsoNormal>A <b>bold<span style='mso-spacerun:yes'>&nbsp; </span></b><span style='mso-tab-count:1'>&nbsp;&nbsp; </span><span
style='background:yellow;mso-highlight:yellow'>mark</span><o:p></o:p></p>
<p class=MsoNormal><o:p>&nbsp;</o:p></p>
<p class=MsoListParagraph style='text-indent:-18.0pt;mso-list:l0 level1 lfo1'><![if !supportLists]><span style='mso-list:Ignore'>1.<span
style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp; </span></span><![endif]>one<o:p></o:p></p>
<p class=MsoListParagraph style='text-indent:-18.0pt;mso-list:l1 level2 lfo2'><![if !supportLists]><span style='mso-list:Ignore'>o<span
style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp; </span></span><![endif]>dot<o:p></o:p></p>
<!--EndFragment--></body></html>''';
      final WoDocument document = await pasted(word);
      expect(document.paragraphs.map((WoParagraph p) => '${document.listLabel(p)?.text ?? '-'} ${p.text}'),
          <String>['- A bold  \tmark', '- ', '1. one', 'o dot', '- ']);
      final WoParagraph first = document.paragraphs.first;
      final WoRunFormat format = document.formats.runFormat(first, first.runs.last);
      expect((format.font, format.fontSize, format.highlight, format.shading), ('Calibri', 22, 'yellow', null));
      expect(document.formats.paragraphFormat(first).lineSpacing, 257);
      expect(document.formats.paragraphFormat(first).spaceAfter, 160);
    });

    test('borders and spacing in tables of Word', () async {
      final WoDocument document = await pasted('''
<html><head><meta name=Generator content="Microsoft Word 15"><style>p.MsoNormal {line-height:107%}</style></head><body><table border=1 style='border:none'><tr>
<td width=44 style='width:32.8pt;border:solid windowtext 1.0pt;mso-border-alt:solid windowtext .5pt;padding:0cm 5.4pt 0cm 5.4pt'>
<p class=MsoNormal style='line-height:normal'>a</p></td>
<td width=44 style='width:32.8pt;border:solid windowtext 1.0pt;border-left:none;mso-border-left-alt:dashed red .75pt;mso-border-alt:solid windowtext .5pt'>
<p class=MsoNormal>b</p></td></tr></table></body></html>''');
      final WoTable table = document.body.blocks.whereType<WoTable>().single;
      expect(table.gridColumns, <int>[656, 656]);
      final List<WoBorders> borders = <WoBorders>[for (final WoTableCell c in table.rows.single.cells) document.formats.cellFormat(c).borders];
      expect(borders[0].top, (style: 'single', size: 4, color: null));
      expect(borders[1].left, (style: 'dashed', size: 6, color: 'FF0000'));
      expect(document.paragraphs.where((WoParagraph p) => p.text.isNotEmpty).map((WoParagraph p) => document.formats.paragraphFormat(p).lineSpacing),
          <int>[240, 257]);
    });

    test('tables', () async {
      final WoDocument document = await pasted('''
<table border="1" style="width:600pt"><thead><tr><th width="400">h</th><th colspan=2>w</th></tr></thead>
<tbody><tr><td rowspan="2" bgcolor="#eeeeee">a</td><td style="border:none">b</td><td style="border: 1px solid red">c<ul><li>i</li></ul></td></tr>
<tr><td valign="middle" style="text-align:right">d</td></tr></tbody></table>''');
      expect(document.body.blocks.map((WoBlock b) => b.runtimeType.toString()), <String>['WoParagraph', 'WoTable', 'WoParagraph']);
      final WoTable table = document.body.blocks.whereType<WoTable>().single;
      expect(table.gridColumns.length, 3);
      final List<List<WoTableCell>> cells = <List<WoTableCell>>[for (final WoTableRow row in table.rows) row.cells];
      expect(cells.map((List<WoTableCell> r) => r.map((WoTableCell c) => '${c.gridSpan}${c.verticalMerge ?? ''}').join(' ')),
          <String>['1 2', '1restart 1 1', '1continue 1 1']);
      expect(table.rows.first.isHeader, isTrue);
      expect(cells[1][0].shading, 'EEEEEE');
      final WoCellFormat plain = document.formats.cellFormat(cells[1][1]);
      expect(woBorderVisible(plain.borders.top), isFalse);
      expect(document.formats.cellFormat(cells[1][2]).borders.top, (style: 'single', size: 6, color: 'FF0000'));
      expect(document.formats.cellFormat(cells[2][1]).verticalAlignment, 'center');
      expect(woBorderVisible(document.formats.cellFormat(cells[0][0]).borders.top), isTrue);
    });

    test('a table wider than the page', () async {
      final WoDocument document = await pasted('<table><tr><td width="1500">a</td><td width="500">b</td></tr></table>');
      final List<int> widths = document.body.blocks.whereType<WoTable>().single.gridColumns;
      expect(widths[0] + widths[1], inInclusiveRange(9000, 9600));
      expect(widths[0] / widths[1], closeTo(3, 0.1));
    });

    test('broken and hostile HTML', () async {
      for (final String html in <String>[
        '<table><tr><td colspan=99999999 rowspan=99999999>a<td rowspan=0>b<tr><td>c</table>',
        '<table><tr></tr><tr><td><table><tr><td>a</td></tr></table></td></tr></table>',
        '<ul><ul><ul>a</ul></ul><li>b</ul></p></td>c',
        '<p style="margin:1e999px;text-indent:-99999999pt;font-size:999999pt;line-height:-3;color:rgb(,,)">a</p>',
        '<p style="font-family:\'a&quot;/><w:x>\'">\uD800a</p>',
        '<style>{{{ p { } </style><p class="toString">a',
        '${'<div>' * 5000}a',
        '<b>x</b>${'<table><tr><td>' * 60}a',
        '<ol>${'<ol><li>a' * 40}</ol>',
      ]) {
        final WoDocument document = WoDocument.blank();
        final WoFragment? fragment = await woFragmentFromHtml(html);
        if (fragment == null) continue;
        document.apply(WoInsertFragment(document.paragraphs.first, 0, fragment));
        WoDocument.read(document.save()).paragraphs.toList();
      }
    });
  });

  group('writing', () {
    Future<String> html(String source) async {
      final WoDocument document = await pasted(source);
      final WoParagraph last = document.paragraphs.last;
      return document
          .copyFragment((paragraph: document.paragraphs.first, offset: 0), (paragraph: last, offset: last.text.length))
          .toHtml();
    }

    test('a part of a paragraph has no paragraph', () async {
      expect(await html('a <b>b</b>'), matches(RegExp(r'^<meta charset="utf-8"><span style="[^"]*">a </span><span style="[^"]*"><b>b</b></span>$')));
    });

    test('and reading it again', () async {
      for (final String source in <String>[
        '<p style="margin:0 0 8pt 0;line-height:120%">a  b<b>c</b><br>d</p><p align="right"><i>x</i><u>y</u><s>z</s></p>',
        '<h1>t</h1><ol><li>a<ol><li>b</li></ol></li><li>c</li></ol><ul><li>d</li></ul><h5>u</h5>',
        '<table border=1><tr><td colspan=2>a</td><td rowspan=2 bgcolor=red>b</td></tr><tr><td>c</td><td>d<p>e</p></td></tr></table>',
        '<span style="font:bold 20pt Arial;color:#123456;background:#abcdef;font-variant:small-caps">x</span><mark>y</mark>',
      ]) {
        final WoDocument one = await pasted(source);
        final WoDocument two = await pasted(await html(source));
        String dump(WoDocument d) => <String>[
              for (final WoParagraph p in d.paragraphs)
                if (p.text.isNotEmpty)
                  '${d.listLabel(p)?.text} ${d.formats.paragraphStyleName(p)} ${d.formats.paragraphFormat(p).alignment} '
                      '${d.formats.paragraphFormat(p).lineSpacing} ${d.formats.paragraphFormat(p).spaceAfter} '
                      '${<String>[for (final WoRun r in p.runs) if (r.text.isNotEmpty) '${r.text}${d.formats.runFormat(p, r).hashCode}'].join('|')}',
              for (final WoTable t in d.body.blocks.whereType<WoTable>())
                for (final WoTableRow r in t.rows)
                  for (final WoTableCell c in r.cells)
                    '${c.gridSpan} ${c.verticalMerge} ${c.shading} ${d.formats.cellFormat(c).borders}',
            ].join('\n');
        expect(dump(two), dump(one), reason: '$source\n${await html(source)}');
      }
    });

    test('headings are bold only where the style is', () async {
      expect(await html('<h1>a</h1><p>b</p>'), matches(RegExp('<h1 style="[^"]*"><span style="[^"]*;font-weight:normal">a</span></h1>')));
    });

    test('numbers go on', () async {
      final WoDocument document = await pasted('<ol><li>a</li><li>b</li><li>c</li></ol><p>x</p>');
      final List<WoParagraph> all = document.paragraphs.toList();
      final String text = document.copyFragment((paragraph: all[1], offset: 0), (paragraph: all[3], offset: 1)).toHtml();
      expect(text, contains('<ol start="2"'));
      expect(RegExp('<li').allMatches(text).length, 2);
    });

    test('tabs, spaces and special characters', () async {
      final WoDocument document = WoDocument.blank();
      document.apply(WoInsertText(document.paragraphs.first, 0, ' a\tb   <c> & "d"\u00A0e'));
      final WoParagraph p = document.paragraphs.first;
      final String text = document.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: p.text.length)).toHtml();
      expect((await woFragmentFromHtml(text))!.text, p.text);
    });
  });
}
