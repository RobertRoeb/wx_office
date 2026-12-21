// Compares the layout with Word (or LibreOffice) line by line.
//
//   dart run tool/word_compare.dart make OUT.docx
//       writes the comparison document: paragraphs in Calibri, Cambria,
//       Arial and Times New Roman (fonts with metric compatible free
//       fonts) with different alignments, spacings, indents and tabs,
//       long enough for several pages.
//   dart run tool/word_compare.dart compare DOC.docx LINES.txt
//       compares the layout of DOC.docx with the lines of a PDF that Word
//       or LibreOffice made of it (LINES.txt from tool/pdf_lines.swift:
//       "page<TAB>top<TAB>text" per line, top in twips) and prints the
//       differences.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

void main(List<String> args) {
  if (args.length == 2 && args[0] == 'make') {
    File(args[1]).writeAsBytesSync(makeDocument());
  } else if (args.length == 3 && args[0] == 'compare') {
    exitCode = compare(File(args[1]).readAsBytesSync(), File(args[2]).readAsLinesSync()) ? 0 : 1;
  } else {
    stderr.writeln('usage: word_compare.dart make OUT.docx | compare DOC.docx LINES.txt');
    exitCode = 64;
  }
}

// ------------------------------------------------------------ document

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

const List<String> _vocabulary = <String>[
  'the', 'layout', 'of', 'a', 'page', 'depends', 'on', 'every', 'single', 'width', 'and', 'measure',
  'paragraph', 'with', 'justified', 'text', 'is', 'stretched', 'between', 'margins', 'while', 'tabs',
  'align', 'numbers', 'to', 'their', 'decimal', 'point', 'window', 'document', 'processor', 'writes',
  'deterministic', 'results', 'in', 'twips', 'for', 'all', 'platforms', 'font', 'metrics', 'kerning',
  'pairs', 'like', 'AV', 'To', 'Wa', 'yo', 'offer', 'difficult', 'efficient', 'workflow', 'quality',
  'typography', 'WAVE', 'Tokyo', 'ŁódŹ', 'Ärger', 'über', 'größere', 'Straße', 'café', 'naïve', '1234',
  '56.78', 'hyphen-ated', 'line', 'breaks', 'must', 'be', 'identical', 'everywhere', 'small', 'big',
];

String _words(Random random, int count) {
  final List<String> words = <String>[for (int i = 0; i < count; i++) _vocabulary[random.nextInt(_vocabulary.length)]];
  words[0] = words[0][0].toUpperCase() + words[0].substring(1);
  return '${words.join(' ')}.';
}

String _escape(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _p(String text, {String pPr = '', String rPr = ''}) {
  final String runs = text.split('\t').map((String t) => '<w:t xml:space="preserve">${_escape(t)}</w:t>').join('<w:tab/>');
  return '<w:p>${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}$runs</w:r></w:p>';
}

String _font(String name, int halfPoints) =>
    '<w:rFonts w:ascii="$name" w:hAnsi="$name" w:cs="$name"/><w:sz w:val="$halfPoints"/><w:szCs w:val="$halfPoints"/>';

/// The comparison document.
Uint8List makeDocument() {
  final Random random = Random(25);
  final StringBuffer body = StringBuffer();
  void section(String title) => body.write(_p(title, rPr: '<w:b/>${_font('Arial', 24)}', pPr: '<w:keepNext/><w:spacing w:before="240" w:after="120"/>'));

  section('Calibri 11, left, after 160, line 259');
  for (int i = 0; i < 3; i++) {
    body.write(_p(_words(random, 40 + random.nextInt(40))));
  }
  section('Calibri 11, justified');
  for (int i = 0; i < 2; i++) {
    body.write(_p(_words(random, 60), pPr: '<w:jc w:val="both"/>'));
  }
  section('Calibri 11, kerning from 1 pt');
  for (int i = 0; i < 2; i++) {
    body.write(_p(_words(random, 60), rPr: '<w:kern w:val="2"/>'));
  }
  section('Times New Roman 12, single, centered and right');
  body.write(_p(_words(random, 50), pPr: '<w:spacing w:after="0" w:line="240" w:lineRule="auto"/><w:jc w:val="center"/>', rPr: _font('Times New Roman', 24)));
  body.write(_p(_words(random, 50), pPr: '<w:spacing w:after="0" w:line="240" w:lineRule="auto"/><w:jc w:val="right"/>', rPr: _font('Times New Roman', 24)));
  section('Arial 10, 1.5 lines, indents');
  body.write(_p(_words(random, 70), pPr: '<w:spacing w:line="360" w:lineRule="auto"/><w:ind w:left="720" w:right="1440" w:firstLine="567"/>', rPr: _font('Arial', 20)));
  body.write(_p(_words(random, 70), pPr: '<w:spacing w:line="360" w:lineRule="auto"/><w:ind w:left="1134" w:hanging="567"/>', rPr: _font('Arial', 20)));
  section('Cambria 12, exactly 300, double');
  body.write(_p(_words(random, 60), pPr: '<w:spacing w:line="300" w:lineRule="exact"/>', rPr: _font('Cambria', 24)));
  body.write(_p(_words(random, 60), pPr: '<w:spacing w:line="480" w:lineRule="auto"/>', rPr: _font('Cambria', 24)));
  section('Tabs');
  const String tabs = '<w:tabs><w:tab w:val="left" w:pos="2000"/><w:tab w:val="center" w:pos="5000"/>'
      '<w:tab w:val="right" w:pos="8000"/><w:tab w:val="decimal" w:pos="8900"/></w:tabs><w:spacing w:after="0"/>';
  for (int i = 0; i < 4; i++) {
    body.write(_p('Item ${i + 1}\t${_words(random, 2)}\t${_words(random, 3)}\t${random.nextInt(900)}\t${random.nextInt(99999) / 100}',
        pPr: tabs));
  }
  body.write(_p('Default\tstops\tafter\ttext', pPr: '<w:spacing w:after="0"/>'));
  section('Times New Roman 12, many paragraphs (page breaks, widows)');
  for (int i = 0; i < 30; i++) {
    body.write(_p(_words(random, 20 + random.nextInt(90)), rPr: _font('Times New Roman', 24)));
  }

  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '</Types>');
  add('_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelStyles" Target="styles.xml"/>'
      '<Relationship Id="rId2" Type="$woRelSettings" Target="settings.xml"/></Relationships>');
  add('word/styles.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles xmlns:w="$_w">'
      '<w:docDefaults><w:rPrDefault><w:rPr>${_font('Calibri', 22)}<w:lang w:val="en-US"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="259" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
      '</w:styles>');
  add('word/settings.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:settings xmlns:w="$_w">'
      '<w:defaultTabStop w:val="720"/><w:compat><w:compatSetting w:name="compatibilityMode" '
      'w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>');
  add('word/document.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="$_w"><w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" '
      'w:left="1440" w:header="708" w:footer="708" w:gutter="0"/></w:sectPr></w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

// ------------------------------------------------------------- compare

String _normal(String text) => text.replaceAll(RegExp(r'\s+'), '');

/// Prints where the layout of [docx] differs from [pdfLines]; true if the
/// line breaks and page breaks are the same.
bool compare(List<int> docx, List<String> pdfLines) {
  final WoDocumentLayout layout = woLayoutDocument(WoDocument.read(docx));
  final List<({int page, int top, String text})> ours = <({int page, int top, String text})>[];
  for (final WoPage page in layout.pages) {
    for (final WoPlacedLine placed in page.lines) {
      final String text = placed.line.boxes
          .map((WoLayoutBox b) => b.kind == WoBoxKind.text || b.kind == WoBoxKind.hyphen ? b.text : ' ')
          .join();
      if (_normal(text).isEmpty) continue;
      ours.add((page: page.number, top: placed.y, text: text));
    }
  }
  final List<({int page, int top, String text})> theirs = <({int page, int top, String text})>[
    for (final String line in pdfLines)
      if (line.split('\t').length >= 3)
        (page: int.parse(line.split('\t')[0]), top: int.parse(line.split('\t')[1]), text: line.split('\t').sublist(2).join(' ')),
  ];
  int same = 0;
  int differentBreak = 0;
  int differentPage = 0;
  final List<int> offsets = <int>[];
  final int n = min(ours.length, theirs.length);
  int i = 0;
  int j = 0;
  while (i < ours.length && j < theirs.length) {
    final ({int page, int top, String text}) a = ours[i];
    final ({int page, int top, String text}) b = theirs[j];
    if (_normal(a.text) == _normal(b.text)) {
      same++;
      if (a.page != b.page) {
        differentPage++;
        stdout.writeln('page differs: ours ${a.page}, theirs ${b.page}: ${a.text}');
      } else {
        offsets.add(b.top - a.top);
      }
      i++;
      j++;
      continue;
    }
    differentBreak++;
    stdout.writeln('line differs (page ${a.page}/${b.page}):\n  ours:   ${a.text}\n  theirs: ${b.text}');
    // Resynchronise at the next line that starts the same in both.
    int skipOurs = 1;
    int skipTheirs = 1;
    bool found = false;
    for (int d = 1; d < 6 && !found; d++) {
      for (int x = 0; x <= d && !found; x++) {
        final int ii = i + x;
        final int jj = j + d - x;
        if (ii < ours.length && jj < theirs.length && _normal(ours[ii].text) == _normal(theirs[jj].text)) {
          skipOurs = x;
          skipTheirs = d - x;
          found = true;
        }
      }
    }
    i += found ? skipOurs : 1;
    j += found ? skipTheirs : 1;
  }
  offsets.sort();
  stdout.writeln('lines: ours ${ours.length}, theirs ${theirs.length} (compared $n); same $same, '
      'different breaks $differentBreak, same line on another page $differentPage');
  if (offsets.isNotEmpty) {
    stdout.writeln('top of PDF text minus our line top (twips): min ${offsets.first}, '
        'median ${offsets[offsets.length ~/ 2]}, max ${offsets.last}');
  }
  stdout.writeln('pages: ours ${layout.pages.length}, theirs ${theirs.isEmpty ? 0 : theirs.last.page}');
  return differentBreak == 0 && differentPage == 0 && ours.length == theirs.length;
}
