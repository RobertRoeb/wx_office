import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

WoDocument _doc(String body) {
  final WoDocxPackage package = WoDocument.blank(bare: true).package;
  package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>'));
  return WoDocument.fromPackage(package);
}

String _xml(WoDocument d) => d.package.xmlOf(d.mainPart).rootElement.toXmlString();

// a tracked change of the author [by]
String _c(String kind, String content, {String by = 'Ann'}) =>
    '<w:$kind w:id="1" w:author="$by" w:date="2026-03-04T05:06:07Z">$content</w:$kind>';
String _r(String text, {String rPr = ''}) => '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}<w:t>$text</w:t></w:r>';
String _gone(String text) => '<w:r><w:delText>$text</w:delText></w:r>';
String _ins(String text, {String by = 'Ann'}) => _c('ins', _r(text), by: by);
String _del(String text, {String by = 'Ann'}) => _c('del', _gone(text), by: by);
// a paragraph; [mark]: kinds of changes of its mark
String _p(String content, {String mark = '', String style = '', String by = 'Ann'}) =>
    '<w:p><w:pPr>${style.isEmpty ? '' : '<w:pStyle w:val="$style"/>'}'
    '${mark.isEmpty ? '' : '<w:rPr>${mark.split(' ').map((String k) => _c(k, '', by: by)).join()}</w:rPr>'}</w:pPr>$content</w:p>';

// the footnotes that are not separators
int _notes(WoDocument d) => RegExp('<w:footnote w:id=').allMatches(
    d.package.xmlOf(d.storyParts.firstWhere((String p) => p.contains('footnotes'))).rootElement.toXmlString()).length;

WoTextPoint _start(WoDocument d) => (paragraph: d.paragraphs.first, offset: 0);

// Accepts or rejects all; checks that it can be undone and done again.
WoChange _all(WoDocument d, {required bool accept, WoTextPoint? place}) {
  final String before = _xml(d);
  final WoChange change = d.apply(WoResolveChanges.all(place ?? _start(d), accept: accept));
  final String after = _xml(d);
  expect(d.hasTrackedChanges, isFalse);
  change.undo();
  expect(_xml(d), before);
  change.redo();
  expect(_xml(d), after);
  return change;
}

(String, String) _both(String body) {
  final WoDocument a = _doc(body);
  _all(a, accept: true);
  final WoDocument r = _doc(body);
  _all(r, accept: false);
  return (a.text, r.text);
}

String _styles(WoDocument d) => <String>[
      for (final RegExpMatch m in RegExp('<w:p>.*?</w:p>').allMatches(_xml(d)))
        RegExp('pStyle w:val="(.*?)"').firstMatch(m[0]!)?[1] ?? '-',
    ].join(' ');

void main() {
  test('text', () {
    expect(_both(_p('${_r('a')}${_ins('b')}${_del('c')}${_r('d')}')), ('abd', 'acd'));
    // inserted by one, deleted by another
    expect(_both(_p('${_r('a')}${_c('ins', _del('b', by: 'Bob'))}')), ('a', 'a'));
    final WoDocument d = _doc(_p('${_r('a')}${_c('ins', _del('b', by: 'Bob'))}'));
    d.apply(WoResolveChanges(<WoTrackedChange>[d.trackedChanges[1]], _start(d), accept: false));
    expect((d.text, d.trackedChanges.single.kind), ('ab', WoTrackedChangeKind.insertion));
    // a link that is empty goes
    final WoDocument l = _doc(_p('${_r('a')}<w:hyperlink w:anchor="x">${_ins('b')}</w:hyperlink>'));
    _all(l, accept: false);
    expect(_xml(l), isNot(contains('hyperlink')));
  });

  test('changes in one piece are one change', () {
    final WoDocument d = _doc('${_p('${_r('a')}${_ins('b')}${_ins('c')}', mark: 'ins')}${_p(_ins('d'), mark: 'ins')}'
        '${_p('${_ins('e')}${_r('f')}${_ins('g')}${_ins('h', by: 'Bob')}${_del('i')}${_ins('j', by: 'Bob')}')}');
    final List<WoTrackedChange> all = d.trackedChanges;
    expect(all.map((WoTrackedChange c) => '${c.kind.name} ${c.author} ${c.text}').toList(), <String>[
      'insertion Ann bc\nd\ne',
      'insertion Ann g',
      'insertion Bob h',
      'deletion Ann i',
      'insertion Bob j',
    ]);
    expect((all[0].start.paragraph, all[0].start.offset), (d.paragraphs.first, 1));
    expect((all[0].end.paragraph, all[0].end.offset), (d.paragraphs.last, 1));
    expect((all[3].start.offset, all[3].end.offset), (4, 4));
    expect(all[0].date, DateTime(2026, 3, 4, 5, 6, 7));
    final WoChange change = d.apply(WoResolveChanges(<WoTrackedChange>[all.first], all.first.start, accept: false));
    expect((d.text, change.caret.offset), ('afghj', 1));
    expect(d.trackedChanges.length, 4);
  });

  test('paragraph marks: which paragraph gives the formatting', () {
    // split: the second mark is the original one
    WoDocument d = _doc('${_p(_r('a'), mark: 'ins', style: 'X')}${_p(_r('b'), style: 'Y')}');
    _all(d, accept: false);
    expect((d.text, _styles(d)), ('ab', 'Y'));
    // joined: as when text is deleted
    d = _doc('${_p('${_r('a')}${_del('b')}', mark: 'del', style: 'X')}${_p(_del('c'), mark: 'del', style: 'Z')}'
        '${_p('${_del('d')}${_r('e')}', style: 'Y')}');
    _all(d, accept: true);
    expect((d.text, _styles(d)), ('ae', 'X'));
    // a whole paragraph
    d = _doc('${_p(_del('a'), mark: 'del', style: 'X')}${_p(_r('b'), style: 'Y')}');
    _all(d, accept: true);
    expect((d.text, _styles(d)), ('b', 'Y'));
    // Enter at the end of a paragraph
    d = _doc('${_p(_r('a'), mark: 'ins', style: 'X')}${_p('', style: 'Y')}');
    _all(d, accept: false);
    expect((d.text, _styles(d)), ('a', 'X'));
    // the other answer leaves both
    expect(_both('${_p(_r('a'), mark: 'ins')}${_p(_r('b'))}').$1, 'a\nb');
    expect(_both('${_p(_r('a'), mark: 'del')}${_p(_r('b'))}').$2, 'a\nb');
  });

  test('a mark that stays goes over to the joined paragraph, with the section', () {
    final WoDocument d = _doc('${_p(_r('a'), mark: 'del')}'
        '<w:p><w:pPr><w:rPr>${_c('ins', '', by: 'Bob')}</w:rPr><w:sectPr><w:pgSz w:w="1"/></w:sectPr></w:pPr>${_r('b')}</w:p>${_p(_r('c'))}');
    d.apply(WoResolveChanges(<WoTrackedChange>[d.trackedChanges.first], _start(d), accept: true));
    expect(d.text, 'ab\nc');
    expect(d.paragraphs.first.trackedMark.insertion!.author, 'Bob');
    expect('sectPr>'.allMatches(_xml(d)).length, 2);
    expect(_xml(d).indexOf('<w:rPr>'), lessThan(_xml(d).indexOf('<w:sectPr>')));
  });

  test('before tables and at the end of cells', () {
    String table(String cell, {String row = ''}) => '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="900"/></w:tblGrid>'
        '<w:tr>${row.isEmpty ? '' : '<w:trPr>${_c(row, '')}</w:trPr>'}<w:tc><w:tcPr/>$cell</w:tc></w:tr></w:tbl>';
    // an empty paragraph goes, but not between two tables
    WoDocument d = _doc('${_p(_r('a'))}${_p(_del('b'), mark: 'del')}${table(_p(_r('c')))}'
        '${_p(_del('d'), mark: 'del')}${table(_p(_del('e'), mark: 'del'))}${_p(_r('f'))}');
    _all(d, accept: true);
    expect(d.text, 'a\nc\n\n\nf');
    // a table with all its rows
    d = _doc('${_p(_r('a'))}${table(_p(_ins('b'), mark: 'ins'), row: 'ins')}${_p(_r('c'))}');
    expect(d.trackedChanges.single.text, 'b\n');
    final WoChange change = _all(d, accept: false, place: (paragraph: d.paragraphs.elementAt(1), offset: 1));
    expect((d.text, change.caret.paragraph.text, change.caret.offset), ('a\nc', 'c', 0));
    expect(_xml(d), isNot(contains('<w:tbl>')));
  });

  test('one of several rows', () {
    String row(String text, [String kind = '']) =>
        '<w:tr><w:trPr>${kind.isEmpty ? '' : _c(kind, '')}</w:trPr><w:tc><w:tcPr/>${_p(_r(text))}</w:tc></w:tr>';
    final String body = '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="900"/></w:tblGrid>'
        '${row('a')}${row('b', 'ins')}${row('c', 'ins')}${row('d', 'del')}</w:tbl>${_p('')}';
    expect(_doc(body).trackedChanges.length, 2);
    expect(_both(body), ('a\nb\nc\n', 'a\nd\n'));
  });

  test('formatting', () {
    final String body = '<w:p><w:pPr><w:jc w:val="center"/><w:rPr>${_c('ins', '')}<w:b/>'
        '${_c('rPrChange', '<w:rPr><w:i/></w:rPr>')}</w:rPr>${_c('pPrChange', '<w:pPr><w:keepNext/></w:pPr>')}</w:pPr>'
        '${_r('a', rPr: '<w:b/>${_c('rPrChange', '<w:rPr/>')}')}${_r('b', rPr: '<w:u/>${_c('rPrChange', '<w:rPr><w:b/></w:rPr>')}')}</w:p>${_p('')}';
    final WoDocument d = _doc(body);
    final WoTrackedChange format = d.trackedChanges.first;
    expect((format.kind, format.start.offset, format.end.offset), (WoTrackedChangeKind.formatting, 0, 2));
    d.apply(WoResolveChanges(<WoTrackedChange>[format], _start(d), accept: false));
    expect(
        _xml(d),
        contains('<w:p><w:pPr><w:keepNext/><w:rPr>${_c('ins', '')}<w:i/></w:rPr></w:pPr>'
            '${_r('a')}${_r('b', rPr: '<w:b/>')}</w:p>'));
    final WoDocument a = _doc(body);
    _all(a, accept: true);
    expect(_xml(a), contains('<w:pPr><w:jc w:val="center"/><w:rPr><w:b/></w:rPr></w:pPr>${_r('a', rPr: '<w:b/>')}'));
  });

  test('section, table and cell formatting', () {
    final String body = '<w:tbl><w:tblPr><w:jc w:val="center"/>${_c('tblPrChange', '<w:tblPr><w:jc w:val="left"/></w:tblPr>')}</w:tblPr>'
        '<w:tblGrid><w:gridCol w:w="900"/><w:tblGridChange w:id="1"><w:tblGrid><w:gridCol w:w="800"/></w:tblGrid></w:tblGridChange></w:tblGrid>'
        '<w:tr><w:tc><w:tcPr><w:tcW w:w="900"/>${_c('tcPrChange', '<w:tcPr><w:tcW w:w="800"/></w:tcPr>')}</w:tcPr>${_p(_r('a'))}</w:tc></w:tr></w:tbl>'
        '${_p('')}<w:sectPr><w:headerReference w:type="default"/><w:pgSz w:w="5"/>${_c('sectPrChange', '<w:sectPr><w:pgSz w:w="4"/></w:sectPr>')}</w:sectPr>';
    final WoDocument d = _doc(body);
    // (the change of the grid has no author)
    expect(d.trackedChanges.map((WoTrackedChange c) => c.author).toList(), <String>['Ann', '', 'Ann']);
    _all(d, accept: false);
    expect(_xml(d), contains('<w:tblPr><w:jc w:val="left"/></w:tblPr><w:tblGrid><w:gridCol w:w="800"/></w:tblGrid>'));
    expect(_xml(d), contains('<w:tcPr><w:tcW w:w="800"/></w:tcPr>'));
    expect(_xml(d), contains('<w:sectPr><w:headerReference w:type="default"/><w:pgSz w:w="4"/></w:sectPr>'));
  });

  test('both halves of a move', () {
    String range(String kind, String name, int id) => '<w:${kind}RangeStart w:id="$id" w:author="Ann" w:name="$name"/>';
    final String body = '${_p('${_r('a')}${range('moveFrom', 'm1', 5)}${_c('moveFrom', _r('b'))}<w:moveFromRangeEnd w:id="5"/>${_ins('x')}')}'
        '${_p(_r('c'))}${range('moveTo', 'm1', 6)}${_p(_c('moveTo', _r('b')), mark: 'moveTo')}<w:moveToRangeEnd w:id="6"/>${_p(_r('d'))}';
    for (final bool accept in <bool>[true, false]) {
      final WoDocument d = _doc(body);
      final WoTrackedChange to = d.trackedChanges.singleWhere((WoTrackedChange c) => c.kind == WoTrackedChangeKind.moveTo);
      final WoChange change = d.apply(WoResolveChanges(<WoTrackedChange>[to], to.start, accept: accept));
      expect(d.text, accept ? 'ax\nc\nb\nd' : 'abx\nc\nd');
      expect(_xml(d), isNot(contains('move')));
      expect(d.trackedChanges.single.text, 'x');
      expect(change.caret.paragraph.text, accept ? 'b' : 'd');
    }
  });

  test('comments, bookmarks and notes', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory h = WoHistory(d);
    WoTextPoint at(int o) => (paragraph: d.paragraphs.first, offset: o);
    h.apply(WoInsertText(d.paragraphs.first, 0, 'one two'));
    h.apply(WoInsertNote(d.paragraphs.first, 3, WoNoteKind.footnote, text: 'note'));
    h.apply(WoAddComment(at(5), at(8), 'x', author: (name: 'A', initials: 'A'), date: DateTime(2026)));
    // all of it as an insertion
    final String xml = _xml(d);
    final int from = xml.indexOf('<w:r>');
    final int to = xml.indexOf('</w:p>', from);
    final WoDocxPackage package = d.package;
    package.setBytes(d.mainPart,
        utf8.encode('${xml.substring(0, from)}${_r('k')}${_c('ins', '<w:bookmarkStart w:id="9" w:name="b"/>${xml.substring(from, to)}')}<w:bookmarkEnd w:id="9"/>${xml.substring(to)}'));
    final WoDocument n = WoDocument.fromPackage(package);
    expect((n.commentThreads.length, _notes(n)), (1, 1));
    final WoHistory history = WoHistory(n);
    history.apply(WoResolveChanges.all((paragraph: n.paragraphs.first, offset: 4), accept: false));
    expect((n.text, n.commentThreads.length, _notes(n)), ('k', 0, 0));
    expect(_xml(n), isNot(contains('comment')));
    expect(_xml(n), matches(RegExp('bookmarkStart.*bookmarkEnd')));
    history.undo();
    expect((n.commentThreads.length, _notes(n)), (1, 1));
  });

  test('the place in the text is found again', () {
    final WoDocument d = _doc('${_p('${_r('abc')}${_ins('def')}${_r('ghi')}', mark: 'ins')}${_p(_r('jkl'))}');
    WoTextPoint after(int paragraph, int offset) {
      final WoChange change = d.apply(
          WoResolveChanges.all((paragraph: d.paragraphs.elementAt(paragraph), offset: offset), accept: false));
      final WoTextPoint result = change.caret;
      expect(result.paragraph.text, 'abcghijkl');
      change.undo();
      expect((change.caret.paragraph, change.caret.offset), (d.paragraphs.elementAt(paragraph), offset));
      return result;
    }

    expect(after(0, 2).offset, 2);
    expect(after(0, 5).offset, 3);
    expect(after(0, 8).offset, 5);
    expect(after(1, 0).offset, isIn(<int>[0, 6]));
    expect(after(1, 2).offset, 8);
  });

  test('changes that are gone are refused', () {
    final WoDocument d = _doc(_p('${_r('a')}${_ins('b')}'));
    final List<WoTrackedChange> old = d.trackedChanges;
    _all(d, accept: true);
    final String xml = _xml(d);
    expect(() => d.apply(WoResolveChanges(old, _start(d), accept: true)), throwsA(isA<WoDocxException>()));
    expect(() => d.apply(WoResolveChanges.all(_start(d), accept: true)), throwsA(isA<WoDocxException>()));
    expect(_xml(d), xml);
  });

  test('one after the other gives the same text as all at once', () {
    for (int seed = 0; seed < 150; seed++) {
      final Random random = Random(seed);
      String piece() {
        final String t = String.fromCharCode(97 + random.nextInt(26));
        final String by = random.nextBool() ? 'Ann' : 'Bob';
        return switch (random.nextInt(5)) {
          0 => _ins(t, by: by),
          1 => _del(t, by: by),
          2 => _c('ins', _del(t, by: by)),
          _ => _r(t),
        };
      }

      final StringBuffer body = StringBuffer();
      final int count = 2 + random.nextInt(5);
      for (int i = 0; i < count; i++) {
        final String mark = i == count - 1 ? '' : <String>['', '', 'ins', 'del', 'ins del'][random.nextInt(5)];
        body.write(_p(<String>[for (int k = random.nextInt(4); k > 0; k--) piece()].join(), mark: mark));
      }
      for (final bool accept in <bool>[true, false]) {
        final WoDocument whole = _doc('$body');
        final WoDocument single = _doc('$body');
        final WoHistory history = WoHistory(single);
        final String before = _xml(single);
        if (!whole.hasTrackedChanges) continue;
        _all(whole, accept: accept);
        while (single.hasTrackedChanges) {
          final List<WoTrackedChange> left = single.trackedChanges;
          final WoTrackedChange next = left[random.nextInt(left.length)];
          final WoChange change = history.apply(WoResolveChanges(<WoTrackedChange>[next], next.start, accept: accept));
          expect(single.paragraphs, contains(change.caret.paragraph));
          expect(change.caret.offset, inInclusiveRange(0, change.caret.paragraph.text.length));
        }
        expect(single.text, whole.text, reason: 'seed $seed, accept $accept: $body');
        while (history.canUndo) {
          history.undo();
        }
        expect(_xml(single), before);
      }
    }
  });
}
