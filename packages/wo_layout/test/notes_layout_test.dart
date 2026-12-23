import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

// The expectations are what Word for Mac shows for the same documents:
// pages with space for 17 lines of 230 twips; the separator is 269 high.

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const String _flat = '<w:widowControl w:val="0"/><w:spacing w:before="0" w:after="0" w:line="230" w:lineRule="exact"/>';

class _Builder {
  final Map<String, List<String>> notes = <String, List<String>>{'footnote': <String>[], 'endnote': <String>[]};

  String ref(String note, {String kind = 'footnote', String? custom}) {
    notes[kind]!.add(note);
    return '<w:r><w:${kind}Reference${custom == null ? '' : ' w:customMarkFollows="1"'} w:id="${notes[kind]!.length}"/>'
        '${custom == null ? '' : '<w:t>$custom</w:t>'}</w:r>';
  }

  // A note of [count] paragraphs.
  String note(String name, int count, {String kind = 'footnote'}) => <String>[
        for (int i = 1; i <= count; i++)
          '<w:p><w:pPr>$_flat</w:pPr>${i == 1 ? '<w:r><w:${kind}Ref/></w:r>' : ''}<w:r><w:t>$name$i</w:t></w:r></w:p>',
      ].join();

  String body(String name, int count, {Map<int, String> refs = const <int, String>{}, String pPr = ''}) => <String>[
        for (int i = 1; i <= count; i++)
          '<w:p><w:pPr>$pPr$_flat</w:pPr><w:r><w:t>$name$i</w:t></w:r>${refs[i] ?? ''}</w:p>',
      ].join();

  String section(String pr) => '<w:sectPr>$pr<w:pgSz w:w="11906" w:h="6000"/>'
      '<w:pgMar w:top="1000" w:right="1440" w:bottom="1000" w:left="1440" w:header="300" w:footer="300"/></w:sectPr>';

  WoDocument document(String body, {String pr = ''}) {
    final WoDocxPackage package = WoDocument.blank(bare: true).package;
    for (final String kind in notes.keys) {
      String separator(String type, int id) => '<w:$kind w:type="$type" w:id="$id"><w:p><w:pPr>'
          '<w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:$type/></w:r></w:p></w:$kind>';
      package.addPart(
          'word/${kind}s.xml',
          utf8.encode('<w:${kind}s xmlns:w="$_w">${separator('separator', -1)}${separator('continuationSeparator', 0)}'
              '${<String>[for (int i = 0; i < notes[kind]!.length; i++) '<w:$kind w:id="${i + 1}">${notes[kind]![i]}</w:$kind>'].join()}'
              '</w:${kind}s>'),
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.${kind}s+xml');
      package.addRelationship('word/document.xml', '$_r/${kind}s', 'word/${kind}s.xml');
    }
    package.setBytes('word/document.xml',
        utf8.encode('<w:document xmlns:w="$_w"><w:body>$body${section(pr)}</w:body></w:document>'));
    return WoDocument.fromPackage(package);
  }
}

String _text(WoPlacedContent? content) => <String>[
      for (final WoPlacedLine l in content?.lines ?? const <WoPlacedLine>[])
        l.line.boxes.map((WoLayoutBox b) => b.kind == WoBoxKind.object ? '-' : b.text).join(),
    ].join(' ');

// The pages as body | footnotes | endnotes.
List<String> _pages(WoDocument document) => <String>[
      for (final WoPage p in woLayoutDocument(document).pages)
        <String>[_text(p), _text(p.footnotes), _text(p.endnotes)].join('|'),
    ];

String _range(String name, int from, int to) => <String>[for (int i = from; i <= to; i++) '$name$i'].join(' ');

void main() {
  test('at the bottom of the page', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(b.body('A', 3, refs: <int, String>{2: b.ref(b.note('n', 2))}));
    expect(_pages(d), <String>['A1 A21 A3|- 1n1 n2|']);
    final WoPlacedContent notes = woLayoutDocument(d).pages.single.footnotes!;
    expect(notes.lines.last.y + notes.lines.last.line.height, 5000);
    expect(notes.lines.first.line.boxes.single.width, 2880);
  });

  test('beneath the text', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(b.body('A', 3, refs: <int, String>{2: b.ref(b.note('n', 2))}),
        pr: '<w:footnotePr><w:pos w:val="beneathText"/></w:footnotePr>');
    expect(woLayoutDocument(d).pages.single.footnotes!.lines.first.y, 1000 + 3 * 230);
  });

  test('a note is split; then no more text goes on the page', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(b.body('A', 20, refs: <int, String>{14: b.ref(b.note('n', 4))}));
    expect(_pages(d), <String>['${_range('A', 1, 13)} A141|- 1n1 n2|', '${_range('A', 15, 20)}|- n3 n4|']);
  });

  test('the line goes on with its note', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(b.body('A', 20, refs: <int, String>{17: b.ref(b.note('n', 1))}));
    expect(_pages(d), <String>['${_range('A', 1, 16)}||', 'A171 A18 A19 A20|- 1n1|']);
  });

  test('a note higher than a page', () {
    final _Builder b = _Builder();
    final List<String> pages = _pages(b.document(b.body('A', 3, refs: <int, String>{1: b.ref(b.note('n', 40))})));
    expect(pages, <String>[
      'A11|- 1n1 ${_range('n', 2, 15)}|',
      '|- ${_range('n', 16, 31)}|',
      'A2 A3|- ${_range('n', 32, 40)}|',
    ]);
  });

  test('two notes on a line need a start on the page', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(
        b.body('A', 20, refs: <int, String>{13: b.ref(b.note('n', 1)) + b.ref(b.note('m', 1)), 14: b.ref(b.note('o', 1))}));
    expect(_pages(d), <String>['${_range('A', 1, 12)} A1312|- 1n1 2m1|', 'A143 ${_range('A', 15, 20)}|- 3o1|']);
  });

  test('numbers that start again on every page', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(
        b.body('A', 20, refs: <int, String>{1: b.ref(b.note('n', 1)), 2: b.ref(b.note('m', 1)), 19: b.ref(b.note('o', 1))}),
        pr: '<w:footnotePr><w:numRestart w:val="eachPage"/></w:footnotePr>');
    expect(_pages(d), <String>['A11 A22 ${_range('A', 3, 14)}|- 1n1 2m1|', 'A15 A16 A17 A18 A191 A20|- 1o1|']);
  });

  test('in a table: with the row; a repeated header does not repeat the note', () {
    final _Builder b = _Builder();
    String row(String text, [String ref = '', String pr = '']) => '<w:tr>$pr<w:tc><w:tcPr><w:tcW w:w="4000" w:type="dxa"/></w:tcPr>'
        '<w:p><w:pPr>$_flat</w:pPr><w:r><w:t>$text</w:t></w:r>$ref</w:p></w:tc></w:tr>';
    final WoDocument d = b.document('<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid>'
        '${row('H', b.ref(b.note('h', 1)), '<w:trPr><w:tblHeader/></w:trPr>')}'
        '${<String>[for (int i = 1; i <= 20; i++) row('r$i', i == 15 ? b.ref(b.note('n', 1)) : '')].join()}</w:tbl>'
        '${b.body('A', 1)}');
    expect(_pages(d), <String>['H1 ${_range('r', 1, 14)}|- 1h1|', 'H1 r152 ${_range('r', 16, 20)} A1|- 2n1|']);
  });

  test('the rest of a note comes before the next section', () {
    final _Builder b = _Builder();
    final String last = b.ref(b.note('n', 20));
    final WoDocument d = b.document('${b.body('A', 1)}<w:p><w:pPr>$_flat${b.section('')}</w:pPr>'
        '<w:r><w:t>A2</w:t></w:r>$last</w:p>${b.body('B', 1)}');
    expect(_pages(d), <String>['A1 A21|- 1n1 ${_range('n', 2, 14)}|', '|- ${_range('n', 15, 20)}|', 'B1||']);
  });

  test('endnotes after the text, over pages', () {
    List<String> pages(int lines) {
      final _Builder b = _Builder();
      return _pages(b.document(b.body('A', lines, refs: <int, String>{
        1: b.ref(b.note('n', 3, kind: 'endnote'), kind: 'endnote'),
        2: b.ref(b.note('f', 1)),
      })));
    }

    expect(pages(13), <String>['A1i A21 ${_range('A', 3, 13)}|- 1f1|- in1', '||- n2 n3']);
    // the line above the notes does not stand alone
    expect(pages(14), <String>['A1i A21 ${_range('A', 3, 14)}|- 1f1|', '||- in1 n2 n3']);
  });

  test('a change of the numbers lays the references out again', () {
    final _Builder b = _Builder();
    final WoDocument d =
        b.document(b.body('A', 3, refs: <int, String>{1: b.ref(b.note('n', 1)), 3: b.ref(b.note('m', 1))}));
    final WoLayoutJob before = WoLayoutJob(d);
    while (!before.step(100)) {}
    final WoParagraph first = d.paragraphs.first;
    d.apply(WoDeleteText((paragraph: first, offset: 2), (paragraph: first, offset: 3)));
    final WoLayoutJob job = WoLayoutJob(d, reuse: before);
    while (!job.step(100)) {}
    expect(_text(job.layout.pages.single), 'A1 A2 A31');
    expect(_text(job.layout.pages.single.footnotes), '- 1m1');
  });

  test('a thousand notes in a long document', () {
    final _Builder b = _Builder();
    final WoDocument d = b.document(b.body('A', 14000,
        refs: <int, String>{for (int i = 1; i <= 14000; i += 14) i: b.ref(b.note('n', 1))}));
    final Stopwatch watch = Stopwatch()..start();
    final int pages = woLayoutDocument(d).pages.length;
    printOnFailure('${watch.elapsedMilliseconds} ms');
    expect(pages, 1000);
    expect(watch.elapsedMilliseconds, lessThan(5000));
  });
}
