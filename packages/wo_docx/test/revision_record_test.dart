import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// A document whose changes are recorded for Ann.
WoDocument _doc(String body, {bool track = true}) {
  final WoDocxPackage package = WoDocument.blank().package;
  package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>'));
  final WoDocument d = WoDocument.fromPackage(package)
    ..editorName = 'Ann'
    ..clock = () => DateTime(2026, 12, 31, 10, 20, 30);
  if (track) d.apply(WoSetTracking(true, caret: _at(d, 0, 0)));
  return d;
}

String _r(String text, {String rPr = ''}) =>
    '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}<w:t xml:space="preserve">$text</w:t></w:r>';
String _by(String who, String kind, String content) =>
    '<w:$kind w:id="1" w:author="$who" w:date="2026-03-04T05:06:07Z">$content</w:$kind>';
String _p(String content, {String style = ''}) =>
    '<w:p>${style.isEmpty ? '' : '<w:pPr><w:pStyle w:val="$style"/></w:pPr>'}$content</w:p>';

// (the body: edits may declare namespaces before it)
String _xml(WoDocument d) => d.package.xmlOf(d.mainPart).rootElement.childElements.single.toXmlString();
WoTextPoint _at(WoDocument d, int paragraph, int offset) =>
    (paragraph: d.paragraphs.elementAt(paragraph), offset: offset);

// The changes as "+inserted", "-deleted", "~" for formatting.
String _changes(WoDocument d) => <String>[
      for (final WoTrackedChange c in d.trackedChanges)
        switch (c.kind) {
          WoTrackedChangeKind.insertion => '+${c.text}',
          WoTrackedChangeKind.deletion => '-${c.text}',
          _ => '~',
        },
    ].join('|');

void _resolve(WoDocument d, {required bool accept}) {
  if (d.hasTrackedChanges) d.apply(WoResolveChanges.all(_at(d, 0, 0), accept: accept));
  expect(d.hasTrackedChanges, isFalse);
}

// The text with its styles and bold letters in capitals.
String _look(WoDocument d) => <String>[
      for (final WoParagraph p in d.paragraphs)
        '${d.formats.paragraphStyleName(p)}/${d.formats.paragraphFormat(p).alignment}:${<String>[
          for (final WoRun r in p.runs) d.formats.runFormat(p, r).bold ? r.text.toUpperCase() : r.text,
        ].join()}',
    ].join('\n');

// The text as it is if all is accepted.
String _accepted(WoDocument d) {
  final List<WoParagraph> all = d.paragraphs.toList();
  return <String>[
    for (final WoParagraph p in all) '${p.text}${p == all.last || p.trackedMark.deletion != null ? '' : '\n'}',
  ].join();
}

void main() {
  test('the setting', () {
    final WoDocument d = _doc(_p(_r('a')), track: false);
    expect(d.isTracking, isFalse);
    d.apply(WoInsertText(_at(d, 0, 1).paragraph, 1, 'b'));
    expect(d.hasTrackedChanges, isFalse);
    final WoChange change = d.apply(WoSetTracking(true, caret: _at(d, 0, 1)));
    expect((d.isTracking, change.caret.offset), (true, 1));
    expect(WoDocument.read(d.save()).isTracking, isTrue);
    change.undo();
    expect(d.isTracking, isFalse);
    final WoDocument none = WoDocument.blank(bare: true);
    expect(none.isTracking, isFalse);
    none.apply(WoSetTracking(true, caret: _at(none, 0, 0)));
    expect(none.isTracking, isTrue);
  });

  test('typing is one insertion', () {
    final WoDocument d = _doc(_p(_r('ac')));
    WoTextPoint at = _at(d, 0, 1);
    for (final String c in <String>['x', 'y', 'z']) {
      at = d.apply(WoInsertText(at.paragraph, at.offset, c)).caret;
    }
    expect((d.text, _changes(d), at.offset), ('axyzc', '+xyz', 4));
    expect('<w:ins '.allMatches(_xml(d)).length, 1);
    expect(_xml(d), contains('<w:r><w:t>xyz</w:t></w:r>'));
    expect(_xml(d), contains('w:author="Ann" w:date="2026-12-31T10:20:30Z"'));
    // what one has inserted oneself is really deleted
    d.apply(WoDeleteText(_at(d, 0, 0), _at(d, 0, 3)));
    expect((d.text, _changes(d)), ('zc', '-a|+z'));
  });

  test('in an insertion of somebody else', () {
    final WoDocument d = _doc(_p(_by('Bob', 'ins', _r('abcd'))));
    d.apply(WoInsertText(d.paragraphs.first, 2, 'X'));
    expect(<String>[for (final WoTrackedChange c in d.trackedChanges) '${c.author} ${c.text}'],
        <String>['Bob ab', 'Ann X', 'Bob cd']);
    d.apply(WoDeleteText(_at(d, 0, 0), _at(d, 0, 1)));
    expect(d.text, 'bXcd');
    expect(_xml(d), matches(RegExp('<w:ins [^>]*"Bob"[^>]*><w:del [^>]*"Ann"')));
    final List<String> ids = <String>[for (final RegExpMatch m in RegExp('w:id="(.*?)"').allMatches(_xml(d))) m[1]!];
    expect(ids.toSet().length, ids.length);
  });

  test('deleting and replacing', () {
    final WoDocument d = _doc(_p('${_r('The ')}${_r('old', rPr: '<w:b/>')}${_r(' text')}'));
    for (int i = 7; i > 4; i--) {
      expect(d.apply(WoDeleteText(_at(d, 0, i - 1), _at(d, 0, i))).caret.offset, i - 1);
    }
    expect((d.text, _changes(d)), ('The  text', '-old'));
    expect('<w:del '.allMatches(_xml(d)).length, 1);
    d.apply(WoInsertText(d.paragraphs.first, 4, 'new', replaces: true));
    expect((d.text, _changes(d)), ('The new text', '-old|+new'));
    // found and replaced
    final WoHistory history = WoHistory(d);
    final WoSearch search = WoSearch('text');
    history.transact('', () => history.replaceMatch(search, d.find(search).single, 'word'));
    expect((d.text, _changes(d)), ('The new word', '-old|+new|-text|+word'));
    _resolve(d, accept: false);
    expect(_look(d), 'Normal/left:The OLD text');
  });

  test('a paragraph whose text is all deleted keeps its formatting for what is typed', () {
    final WoDocument d = _doc(_p(_r('abc', rPr: '<w:b/>')));
    d.apply(WoDeleteText(_at(d, 0, 0), _at(d, 0, 3)));
    d.apply(WoInsertText(d.paragraphs.first, 0, 'x'));
    expect((_look(d), _changes(d)), ('Normal/left:X', '-abc|+x'));
  });

  test('Enter, and taking it back', () {
    final WoDocument d = _doc('${_p(_r('abcd'), style: 'Heading1')}${_p(_r('e'))}');
    final String before = _look(d);
    d.apply(WoSplitParagraph(d.paragraphs.first, 2));
    expect((d.text, _changes(d)), ('ab\ncd\ne', '+\n'));
    d.apply(WoDeleteText(_at(d, 0, 2), _at(d, 1, 0)));
    expect((d.text, _changes(d), _look(d)), ('abcd\ne', '', before));
    // the end of a paragraph that was there before stays, marked
    d.apply(WoDeleteText(_at(d, 0, 3), _at(d, 1, 0)));
    expect((d.text, _changes(d)), ('abc\ne', '-d\n'));
    d.apply(WoResolveChanges.all(_at(d, 0, 0), accept: true));
    expect(d.text, 'abce');
  });

  test('formatting', () {
    final WoDocument d = _doc('${_p(_r('abc'))}${_p(_r('def'))}');
    final String before = _look(d);
    const WoCharacterFormat bold = WoCharacterFormat(bold: true);
    d.apply(WoFormatText(_at(d, 0, 1), _at(d, 0, 2), bold));
    expect((_changes(d), _look(d)), ('~', 'Normal/left:aBc\nNormal/left:def'));
    d.apply(WoFormatText(_at(d, 0, 1), _at(d, 0, 2), const WoCharacterFormat(italic: true)));
    expect('<w:rPrChange '.allMatches(_xml(d)).length, 1);
    // back to what it was: no change any more
    d.apply(WoFormatText(_at(d, 0, 1), _at(d, 0, 2), const WoCharacterFormat(bold: false, italic: false)));
    expect(_changes(d), '');
    d.apply(WoFormatParagraphs(_at(d, 0, 0), _at(d, 1, 1), const WoParagraphSettings(alignment: 'center')));
    d.apply(WoSetParagraphStyle(_at(d, 1, 0), _at(d, 1, 0), 'heading 1'));
    d.apply(WoSetList(_at(d, 0, 0), _at(d, 0, 0), WoListKind.bullet));
    expect('<w:pPrChange '.allMatches(_xml(d)).length, 2);
    _resolve(d, accept: false);
    expect(_look(d), before);
    expect(d.formats.listOf(d.paragraphs.first), isNull);
    // not for what one has just typed
    d.apply(WoInsertText(d.paragraphs.first, 0, 'x'));
    d.apply(WoFormatText(_at(d, 0, 0), _at(d, 0, 1), bold));
    expect(_changes(d), '+x');
  });

  test('fields, notes, links, breaks and tables', () {
    String? before;
    for (final (String name, WoEdit Function(WoDocument d) edit) in <(String, WoEdit Function(WoDocument))>[
      ('field', (WoDocument d) => WoInsertField(d.paragraphs.first, 2, 'PAGE')),
      ('note', (WoDocument d) => WoInsertNote(d.paragraphs.first, 2, WoNoteKind.footnote, text: 'n')),
      ('link', (WoDocument d) => WoSetLink(d.paragraphs.first, 2, 2, text: 'link', url: 'https://example.com')),
      ('page', (WoDocument d) => WoInsertBreak.page(d.paragraphs.first, 2)),
      ('section', (WoDocument d) => WoInsertBreak.section(d.paragraphs.first, 2)),
      ('table', (WoDocument d) => WoInsertTable(d.paragraphs.first, 2, rows: 2, columns: 2)),
      ('table before', (WoDocument d) => WoInsertTable(d.paragraphs.first, 0, rows: 2, columns: 2)),
      ('paragraphs', (WoDocument d) => WoDeleteParagraphs(d.paragraphs.first, d.paragraphs.first)),
      ('last', (WoDocument d) => WoDeleteParagraphs(d.paragraphs.last, d.paragraphs.last)),
    ]) {
      final WoDocument d = _doc('${_p(_r('abcd'), style: 'Heading1')}${_p(_r('e'))}');
      before ??= _look(d);
      final String xml = _xml(d);
      final WoChange change = d.apply(edit(d));
      expect(d.hasTrackedChanges, isTrue, reason: name);
      final String after = _xml(d);
      change.undo();
      expect(_xml(d), xml, reason: name);
      change.redo();
      expect(_xml(d), after, reason: name);
      _resolve(d, accept: false);
      expect(_look(d), before, reason: name);
      expect(d.body.blocks.whereType<WoTable>(), isEmpty, reason: name);
      expect(d.noteReferences, isEmpty, reason: name);
      expect(_xml(d), isNot(contains('fldChar')), reason: name);
    }
  });

  test('a note that is marked as deleted stays until that is accepted', () {
    final WoDocument d = _doc(_p(_r('abcd')), track: false);
    d.apply(WoInsertNote(d.paragraphs.first, 2, WoNoteKind.footnote, text: 'n'));
    d.apply(WoSetTracking(true, caret: _at(d, 0, 0)));
    d.apply(WoDeleteText(_at(d, 0, 1), _at(d, 0, 4)));
    expect(d.text, 'ad');
    final String notes = d.storyParts.firstWhere((String p) => p.contains('footnotes'));
    int count() => RegExp('<w:footnote w:id=').allMatches(d.package.xmlOf(notes).rootElement.toXmlString()).length;
    expect(count(), 1);
    _resolve(d, accept: true);
    expect(count(), 0);
  });

  test('table rows and cells', () {
    String cell(String t) => '<w:tc><w:tcPr/>${_p(_r(t))}</w:tc>';
    WoDocument make() => _doc('${_p(_r('x'))}<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/></w:tblGrid>'
        '<w:tr>${cell('a')}${cell('b')}</w:tr><w:tr>${cell('c')}${cell('d')}</w:tr></w:tbl>${_p(_r('y'))}');
    String rows(WoDocument d) => d.body.blocks
        .whereType<WoTable>()
        .map((WoTable t) => t.rows.map((WoTableRow r) => r.cells.map((WoTableCell c) => c.paragraphs.map((WoParagraph p) => p.text).join('/')).join(',')).join(';'))
        .join('#');
    void check(WoEdit Function(WoDocument d) edit, String accepted, {String rejected = 'a,b;c,d'}) {
      for (final bool accept in <bool>[true, false]) {
        final WoDocument d = make();
        final WoChange change = d.apply(edit(d));
        expect(d.paragraphs, contains(change.caret.paragraph));
        expect(change.caret.offset, lessThanOrEqualTo(change.caret.paragraph.text.length));
        _resolve(d, accept: accept);
        expect(rows(d), accept ? accepted : rejected);
      }
    }

    WoEdit table(WoDocument d, WoTableAction action, [int from = 1, int to = 1]) =>
        WoEditTable(_at(d, from, 0), _at(d, to, 1), action);
    check((WoDocument d) => table(d, WoTableAction.insertRowsBelow), 'a,b;,;c,d');
    check((WoDocument d) => table(d, WoTableAction.deleteRows), 'c,d');
    check((WoDocument d) => table(d, WoTableAction.deleteTable), '');
    check((WoDocument d) => table(d, WoTableAction.clearCells, 1, 3), ',b;,d');
    // text from before the table to behind it
    check((WoDocument d) => WoDeleteText(_at(d, 0, 0), _at(d, 5, 1)), '');
    // a row of one's own goes at once
    final WoDocument d = make();
    d.apply(table(d, WoTableAction.insertRowsBelow));
    d.apply(WoEditTable(_at(d, 3, 0), _at(d, 3, 0), WoTableAction.deleteRows));
    expect((rows(d), _changes(d)), ('a,b;c,d', ''));
  });

  test('pasting several paragraphs', () {
    final WoDocument source = _doc('${_p(_r('one', rPr: '<w:b/>'), style: 'Heading1')}${_p(_r('two'))}${_p(_r('three'))}', track: false);
    final WoFragment fragment = source.copyFragment(_at(source, 0, 0), _at(source, 2, 5));
    for (final int offset in <int>[0, 2, 4]) {
      final WoDocument d = _doc('${_p(_r('abcd'))}${_p(_r('e'))}');
      final String before = _look(d);
      final WoTextPoint caret = d.apply(WoInsertFragment(d.paragraphs.first, offset, fragment)).caret;
      expect((caret.paragraph, caret.offset), (d.paragraphs.elementAt(2), 5));
      expect(_changes(d), '+one\ntwo\nthree');
      _resolve(d, accept: false);
      expect(_look(d), before);
    }
  });

  test('many edits: what is accepted, rejected and undone', () {
    for (int seed = 0; seed < 400; seed++) {
      final Random random = Random(seed);
      final bool others = seed.isOdd;
      final StringBuffer body = StringBuffer();
      for (int i = 0; i < 3; i++) {
        body.write(_p(<String>[
          for (int k = random.nextInt(4); k > 0; k--)
            switch (others ? random.nextInt(4) : 3) {
              0 => _by('Bob', 'ins', _r('pq')),
              1 => _by('Bob', 'del', '<w:r><w:delText>z</w:delText></w:r>'),
              _ => _r('mno', rPr: random.nextBool() ? '<w:b/>' : ''),
            },
        ].join(), style: random.nextBool() ? 'Heading1' : ''));
      }
      final WoDocument d = _doc('$body');
      final String look = _look(d);
      final String before = _xml(d);
      final WoHistory history = WoHistory(d);
      String model = _accepted(d);
      for (int step = 0; step < 12; step++) {
        final List<WoParagraph> all = d.paragraphs.toList();
        (int, WoTextPoint) point() {
          final int i = random.nextInt(all.length);
          final int offset = random.nextInt(all[i].text.length + 1);
          int index = offset;
          for (final WoParagraph p in all.take(i)) {
            index += p.text.length + (p.trackedMark.deletion == null ? 1 : 0);
          }
          return (index, (paragraph: all[i], offset: offset));
        }

        final (int at, WoTextPoint a) = point();
        final WoChange change;
        switch (random.nextInt(5)) {
          case 0 || 1:
            change = history.apply(WoInsertText(a.paragraph, a.offset, 'x$step', replaces: random.nextBool()));
            model = model.replaceRange(at, at, 'x$step');
          case 2:
            change = history.apply(WoSplitParagraph(a.paragraph, a.offset));
            model = model.replaceRange(at, at, '\n');
          case 3:
            final (int to, WoTextPoint b) = point();
            change = history.apply(WoDeleteText(a, b));
            model = model.replaceRange(min(at, to), max(at, to), '');
          default:
            final (int _, WoTextPoint b) = point();
            change = history.apply(WoFormatText(a, b, WoCharacterFormat(bold: random.nextBool())));
        }
        expect(_accepted(d), model, reason: 'seed $seed, step $step, ${change.edit}');
        expect(d.paragraphs, contains(change.caret.paragraph));
        expect(change.caret.offset, inInclusiveRange(0, change.caret.paragraph.text.length));
      }
      final String after = _xml(d);
      while (history.canUndo) {
        history.undo();
      }
      expect(_xml(d), before, reason: 'seed $seed');
      while (history.canRedo) {
        history.redo();
      }
      expect(_xml(d), after);
      final WoDocument other = WoDocument.read(d.save());
      _resolve(other, accept: true);
      expect(other.text, model, reason: 'seed $seed');
      if (others) continue;
      _resolve(d, accept: false);
      expect(_look(d), look, reason: 'seed $seed');
    }
  });
}
