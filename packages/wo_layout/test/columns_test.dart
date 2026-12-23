import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

// The expectations are what Word for Mac shows for the same documents:
// pages with space for 17 lines of 230 twips, two columns at 1440 and 6313.

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const String _two = '<w:cols w:num="2" w:space="720"/>';
const String _continuous = '<w:type w:val="continuous"/>';
const String _page = '<w:br w:type="page"/>';
const String _column = '<w:br w:type="column"/>';

String _flat({int before = 0, int after = 0}) => '<w:widowControl w:val="0"/>'
    '<w:spacing w:before="$before" w:after="$after" w:line="230" w:lineRule="exact"/>';

String _body(String name, int count, {int before = 0, int after = 0, Map<int, String> then = const <int, String>{}}) =>
    <String>[
      for (int i = 1; i <= count; i++)
        '<w:p><w:pPr>${_flat(before: before, after: after)}</w:pPr><w:r><w:t>$name$i</w:t>${then[i] ?? ''}</w:r></w:p>',
    ].join();

String _sect(String pr, {String cols = '<w:cols w:space="720"/>'}) => '<w:sectPr>$pr<w:pgSz w:w="11906" w:h="6000"/>'
    '<w:pgMar w:top="1000" w:right="1440" w:bottom="1000" w:left="1440" w:header="300" w:footer="300"/>$cols</w:sectPr>';

// The end of a section: its properties in the last of [paragraphs].
String _end(String paragraphs, String sect) {
  final int at = paragraphs.lastIndexOf('</w:pPr>');
  return paragraphs.replaceRange(at, at, sect);
}

WoDocument _doc(String body, {List<String> notes = const <String>[], int mode = 15}) {
  final WoDocxPackage package = WoDocument.blank(bare: true).package;
  String separator(String type, int id) => '<w:footnote w:type="$type" w:id="$id"><w:p><w:pPr>'
      '<w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:$type/></w:r></w:p></w:footnote>';
  if (notes.isNotEmpty) {
    package.addPart(
        'word/footnotes.xml',
        utf8.encode('<w:footnotes xmlns:w="$_w">${separator('separator', -1)}${separator('continuationSeparator', 0)}'
            '${<String>[for (int i = 0; i < notes.length; i++) '<w:footnote w:id="${i + 1}">${notes[i]}</w:footnote>'].join()}'
            '</w:footnotes>'),
        contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml');
    package.addRelationship('word/document.xml', '$_r/footnotes', 'word/footnotes.xml');
  }
  package.addPart(
      'word/settings.xml',
      utf8.encode('<w:settings xmlns:w="$_w"><w:compat><w:compatSetting w:name="compatibilityMode" '
          'w:uri="http://schemas.microsoft.com/office/word" w:val="$mode"/></w:compat></w:settings>'),
      contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml');
  package.addRelationship('word/document.xml', '$_r/settings', 'word/settings.xml');
  package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>'));
  return WoDocument.fromPackage(package);
}

String _textOf(WoPlacedLine l) => l.line.boxes.map((WoLayoutBox b) => b.text).join('|');

// The columns of the pages, each as `x: first@y-last`.
List<String> _pages(WoDocument document) => <String>[
      for (final WoPage p in woLayoutDocument(document).pages) _columns(p),
    ];

String _columns(WoPlacedContent content) {
  final List<List<WoPlacedLine>> columns = <List<WoPlacedLine>>[];
  for (final WoPlacedLine l in content.lines) {
    if (columns.isEmpty || columns.last.last.x != l.x || l.y < columns.last.last.y) columns.add(<WoPlacedLine>[]);
    columns.last.add(l);
  }
  return <String>[
    for (final List<WoPlacedLine> c in columns) '${c.first.x}: ${_textOf(c.first)}@${c.first.y}-${_textOf(c.last)}',
  ].join(' | ');
}

void main() {
  test('columns fill one after the other', () {
    expect(_pages(_doc('${_body('A', 40)}${_sect('', cols: _two)}')),
        <String>['1440: A1@1000-A17 | 6313: A18@1000-A34', '1440: A35@1000-A40']);
  });

  test('a continuous section balances them', () {
    expect(
        _pages(_doc('${_end(_body('A', 11), _sect('', cols: _two))}${_body('b', 2)}${_sect(_continuous)}')),
        <String>['1440: A1@1000-A6 | 6313: A7@1000-A11 | 1440: b1@2380-b2']);
    // a section on the next page does not
    expect(_pages(_doc('${_end(_body('A', 11), _sect('', cols: _two))}${_body('b', 2)}${_sect('')}')),
        <String>['1440: A1@1000-A11', '1440: b1@1000-b2']);
    // the last page only
    expect(_pages(_doc('${_end(_body('A', 40), _sect('', cols: _two))}${_body('b', 1)}${_sect(_continuous)}')),
        <String>['1440: A1@1000-A17 | 6313: A18@1000-A34', '1440: A35@1000-A37 | 6313: A38@1000-A40 | 1440: b1@1690-b1']);
  });

  test('three and unequal columns', () {
    const String three = '<w:cols w:num="3" w:space="720"/>';
    expect(_pages(_doc('${_end(_body('A', 10), _sect('', cols: three))}${_body('b', 1)}${_sect(_continuous)}')).single,
        '1440: A1@1000-A4 | 4688: A5@1000-A8 | 7937: A9@1000-A10 | 1440: b1@1920-b1');
    const String unequal = '<w:cols w:num="2" w:equalWidth="0"><w:col w:w="2000" w:space="500"/><w:col w:w="6500"/></w:cols>';
    expect(_pages(_doc('${_body('A', 20)}${_sect('', cols: unequal)}')).single,
        '1440: A1@1000-A17 | 3940: A18@1000-A20');
  });

  test('the space after the text counts since Word 2013', () {
    expect(
        _pages(_doc('${_end(_body('D', 7, before: 100, after: 200), _sect('', cols: _two))}'
                '${_body('b', 1)}${_sect(_continuous)}'))
            .single,
        contains('1440: D1@1100-D4 | 6313: D5@'));
  });

  test('the space below columns', () {
    String space(int lines, int after, int before) {
      final String text = <String>[for (int i = 1; i <= lines; i++) 'A$i'].join('</w:t><w:br/><w:t>');
      return _pages(_doc('${_end('<w:p><w:pPr>${_flat(after: after)}</w:pPr><w:r><w:t>$text</w:t></w:r></w:p>', _sect('', cols: _two))}'
              '${_body('b', 1, before: before)}${_sect(_continuous)}'))
          .single;
    }

    expect(space(5, 160, 0), '1440: A1@1000-A3 | 6313: A4@1000-A5 | 1440: b1@1690-b1');
    expect(space(4, 160, 0), '1440: A1@1000-A2 | 6313: A3@1000-A4 | 1440: b1@1620-b1');
    expect(space(5, 160, 400), '1440: A1@1000-A3 | 6313: A4@1000-A5 | 1440: b1@1930-b1');
    expect(space(5, 500, 100), '1440: A1@1000-A3 | 6313: A4@1000-A5 | 1440: b1@1960-b1');
  });

  test('column breaks', () {
    expect(
        _pages(_doc('${_end(_body('A', 5, then: <int, String>{2: '$_column<w:t>x</w:t>'}), _sect('', cols: _two))}'
                '${_body('b', 1)}${_sect(_continuous)}'))
            .single,
        // not balanced
        '1440: A1@1000-A2 | 6313: x@1000-A5 | 1440: b1@1920-b1');
    // an empty line behind a break at the end of a paragraph
    expect(_pages(_doc('${_body('A', 2, then: <int, String>{1: _column})}${_sect('', cols: _two)}')).single,
        '1440: A1@1000-A1 | 6313: @1000-A2');
    // in one column it goes to the next page
    expect(_pages(_doc('${_body('A', 2, then: <int, String>{1: _column})}${_sect('')}')),
        <String>['1440: A1@1000-A1', '1440: @1000-A2']);
  });

  test('no line behind a page break at the end of a paragraph', () {
    expect(_pages(_doc('${_body('A', 3, before: 200, then: <int, String>{1: _page})}${_sect('')}')),
        <String>['1440: A1@1200-A1', '1440: A2@1000-A3']);
    expect(_pages(_doc('${_body('A', 2, then: <int, String>{1: '$_page$_page'})}${_sect('')}')),
        <String>['1440: A1@1000-A1', '1440: @1000-', '1440: A2@1000-A2']);
    // the end of a section
    expect(_pages(_doc('${_end(_body('A', 1, then: <int, String>{1: _page}), _sect(''))}${_body('b', 1)}${_sect('')}')),
        <String>['1440: A1@1000-A1', '1440: b1@1000-b1']);
    // in columns it ends the page
    expect(_pages(_doc('${_body('A', 2, then: <int, String>{1: _page})}${_sect('', cols: _two)}')),
        <String>['1440: A1@1000-A1', '1440: A2@1000-A2']);
  });

  test('a section in the next column', () {
    String doc(String cols) => '${_end(_body('A', 3), _sect('', cols: _two))}${_body('b', 2)}'
        '${_sect('<w:type w:val="nextColumn"/>', cols: cols)}';
    expect(_pages(_doc(doc(_two))), <String>['1440: A1@1000-A3 | 6313: b1@1000-b2']);
    expect(_pages(_doc(doc('<w:cols/>'))), <String>['1440: A1@1000-A3', '1440: b1@1000-b2']);
  });

  test('the line between columns', () {
    const String sep = '<w:cols w:num="2" w:sep="1" w:space="720"/>';
    List<WoColumnLine> lines(int count) =>
        woLayoutDocument(_doc('${_body('A', count)}${_sect('', cols: sep)}')).pages.first.columnLines;
    expect(lines(20), <WoColumnLine>[(x: 5953, top: 1000, bottom: 4910)]);
    expect(lines(5), isEmpty);
  });

  group('footnotes', () {
    String ref(int id) => '<w:footnoteReference w:id="$id"/>';
    String note(String name, int count) => _body(name, count);

    test('one block below the columns', () {
      final WoDocument d = _doc('${_body('B', 30, then: <int, String>{20: ref(1)})}${_sect('', cols: _two)}',
          notes: <String>[note('n', 3)]);
      final List<WoPage> pages = woLayoutDocument(d).pages;
      // the first column is laid out again
      expect(_columns(pages.first), '1440: B1@1000-B14 | 6313: B15@1000-B28');
      expect(pages.first.footnotes!.lines.map((WoPlacedLine l) => l.x), <int>[1440, 1440, 1440, 6313]);
      expect(_columns(pages[1]), '1440: B29@1000-B30');
    });

    test('the reference does not fit with its note', () {
      final WoDocument d = _doc('${_body('L', 40, then: <int, String>{34: ref(1)})}${_sect('', cols: _two)}',
          notes: <String>[note('n', 1)]);
      final List<WoPage> pages = woLayoutDocument(d).pages;
      expect(_columns(pages.first), '1440: L1@1000-L17 | 6313: L18@1000-L33');
      expect(pages.first.footnotes, isNull);
      expect(pages[1].footnotes, isNotNull);
    });

    test('before Word 2013 at the bottom of the column', () {
      final WoDocument d = _doc('${_body('B', 30, then: <int, String>{20: ref(1)})}${_sect('', cols: _two)}',
          notes: <String>[note('n', 3)], mode: 14);
      final WoPage page = woLayoutDocument(d).pages.first;
      expect(_columns(page), startsWith('1440: B1@1000-B17 | 6313: B18@1000-'));
      expect(page.footnotes!.lines.map((WoPlacedLine l) => l.x).toSet(), <int>{6313});
    });
  });

  test('the caret goes from column to column', () {
    final WoDocument d = _doc('${_end(_body('A', 5), _sect('', cols: _two))}${_body('b', 2)}${_sect(_continuous)}');
    final WoTextMap map = WoTextMap(woLayoutDocument(d).pages);
    // A1 A2 A3 | A4 A5, then b1 b2
    String at(WoTextPosition? p) => p == null ? '-' : '${p.paragraph.text}:${p.offset}';
    final int x = map.caretRect(WoTextPosition(d.paragraphs.elementAt(2), 1))!.x;
    WoTextPosition p = WoTextPosition(d.paragraphs.elementAt(2), 1);
    final List<String> down = <String>[];
    for (WoTextPosition? q = map.lineBelow(p, x); q != null; q = map.lineBelow(q, x)) {
      down.add(at(q));
      p = q;
    }
    expect(down, <String>['A4:1', 'A5:1', 'b1:1', 'b2:1']);
    expect(at(map.lineAbove(WoTextPosition(d.paragraphs.elementAt(5), 1), x)), 'A5:1');
    expect(at(map.lineAbove(WoTextPosition(d.paragraphs.elementAt(3), 1), x)), 'A3:1');
    // clicks
    expect(at(map.positionAt(0, 6300, 1100)), 'A4:0');
    expect(at(map.positionAt(0, 1500, 1300)), startsWith('A2'));
  });

  test('the map takes in a page when its columns are settled', () {
    final WoLayoutJob job = WoLayoutJob(_doc('${_end(_body('A', 11), _sect('', cols: _two))}${_body('b', 2)}${_sect(_continuous)}'));
    final WoTextMap map = WoTextMap(job.pages);
    while (!job.step(1)) {
      map.update();
    }
    map.update();
    expect(map.caretRect(WoTextPosition(job.document.paragraphs.elementAt(6), 0))!.x, 6313);
    expect(map.paragraphs, hasLength(13));
  });

  test('a paragraph goes on in a column of another width', () {
    const String unequal = '<w:cols w:num="2" w:equalWidth="0"><w:col w:w="2000" w:space="500"/><w:col w:w="6500"/></w:cols>';
    final String long = List<String>.generate(200, (int i) => 'w$i').join(' ');
    final WoPage page = woLayoutDocument(_doc('${_body('A', 5)}<w:p><w:pPr>${_flat()}</w:pPr><w:r><w:t>$long</w:t></w:r></w:p>'
            '${_sect('', cols: unequal)}'))
        .pages
        .first;
    final WoPlacedLine right = page.lines.firstWhere((WoPlacedLine l) => l.x > 1440);
    expect(right.layout.width, 6500);
    expect(right.line.boxes.last.x, greaterThan(5000));
  });

  // Whatever is in a document, all text is on the pages, in order, inside
  // the margins.
  test('nothing gets lost', () {
    for (int seed = 0; seed < 200; seed++) {
      final Random random = Random(seed);
      final List<String> notes = <String>[];
      final StringBuffer body = StringBuffer();
      final List<String> expected = <String>[];
      final int sections = 1 + random.nextInt(4);
      int k = 0;
      String cols() => switch (random.nextInt(4)) {
            0 => '<w:cols w:space="720"/>',
            1 => _two,
            2 => '<w:cols w:num="3" w:sep="1" w:space="400"/>',
            _ => '<w:cols w:num="2" w:equalWidth="0"><w:col w:w="2500" w:space="500"/><w:col w:w="6000"/></w:cols>',
          };
      for (int s = 0; s < sections; s++) {
        final String sect = _sect(
            switch (random.nextInt(4)) { 0 => '', 1 => '<w:type w:val="nextColumn"/>', _ => _continuous },
            cols: cols());
        final int count = 1 + random.nextInt(45);
        for (int i = 0; i < count; i++) {
          final String name = 'p${k++}';
          final StringBuffer runs = StringBuffer();
          final int words = random.nextInt(6) == 0 ? 60 : 1;
          for (int j = 0; j < words; j++) {
            runs.write('<w:t xml:space="preserve">$name.$j </w:t>');
            expected.add('$name.$j');
            if (random.nextInt(60) == 0) runs.write(random.nextBool() ? _page : _column);
            if (random.nextInt(25) == 0) {
              notes.add(_body('n${notes.length}.', 1 + random.nextInt(random.nextInt(8) == 0 ? 40 : 6)));
              runs.write('<w:footnoteReference w:id="${notes.length}"/>');
            }
          }
          final String pPr = '<w:pPr>${random.nextInt(8) == 0 ? '<w:keepNext/>' : ''}'
              '${random.nextInt(10) == 0 ? '<w:keepLines/>' : ''}'
              '<w:widowControl w:val="${random.nextInt(2)}"/>'
              '<w:spacing w:before="${100 * random.nextInt(3)}" w:after="${100 * random.nextInt(3)}" w:line="230" w:lineRule="exact"/>';
          final bool last = i == count - 1;
          final String p = '<w:p>$pPr${last && s < sections - 1 ? sect : ''}</w:pPr><w:r>$runs</w:r></w:p>';
          if (!last && random.nextInt(12) == 0) {
            body.write('<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="2000"/></w:tblGrid><w:tr><w:tc>$p</w:tc></w:tr></w:tbl>');
          } else {
            body.write(p);
          }
          if (last && s == sections - 1) body.write(sect);
        }
      }
      final WoDocument d = _doc('$body', notes: notes, mode: random.nextBool() ? 15 : 14);
      final WoLayoutJob job = WoLayoutJob(d);
      int steps = 0;
      while (!job.isDone && steps < 20000) {
        job.step(1);
        steps++;
      }
      expect(job.isDone, isTrue, reason: 'endless, seed $seed');
      final List<WoPage> pages = job.pages;
      final List<String> text = <String>[];
      final Set<String> noteText = <String>{};
      int noteLines = 0;
      for (final WoPage page in pages) {
        // (cells side by side do not matter: there is one in a row)
        for (final WoPlacedLine l in page.lines) {
          text.addAll(RegExp(r'p\d+\.\d+').allMatches(_textOf(l)).map((RegExpMatch m) => m[0]!));
        }
        for (final WoPlacedLine l in page.footnotes?.lines ?? const <WoPlacedLine>[]) {
          final String t = _textOf(l).trim();
          if (!t.startsWith('n')) continue;
          noteLines++;
          noteText.add(t);
        }
      }
      expect(text, expected, reason: 'seed $seed');
      expect(noteText.length, noteLines, reason: 'notes twice, seed $seed');
      expect(noteLines, notes.fold(0, (int n, String x) => n + '<w:p>'.allMatches(x).length), reason: 'notes, seed $seed');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
