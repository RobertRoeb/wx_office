// Captions: where they go, their numbers, and undo.

import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

import 'picture_test.dart' show png;

final WoFragment _picture = WoFragment.picture(WoImageData.read(png(96, 48))!);

String _xml(WoDocument d) => utf8.decode(WoDocxPackage.read(d.save()).bytesOf('word/document.xml')!);

// A document with one paragraph for each of [lines]; `#` in it is a picture.
WoHistory _document(List<String> lines) {
  final WoDocument d = WoDocument.blank();
  for (int i = 0; i < lines.length; i++) {
    if (i > 0) d.apply(WoSplitParagraph(d.paragraphs.last, d.paragraphs.last.text.length));
    final int at = lines[i].indexOf('#');
    final String text = lines[i].replaceFirst('#', '');
    if (text.isNotEmpty) d.apply(WoInsertText(d.paragraphs.last, 0, text));
    if (at >= 0) d.apply(WoInsertFragment(d.paragraphs.last, at, _picture));
  }
  return WoHistory(d);
}

WoTextPoint _caption(WoHistory h, int paragraph, int offset, String text, {String label = 'Figure', bool above = false}) =>
    h.transact('Caption', () => h.insertCaption((paragraph: _ps(h.document)[paragraph], offset: offset),
        label: label, text: text, above: above));

List<WoParagraph> _ps(WoDocument d) => d.paragraphs.toList();

List<String> _texts(WoDocument d) => <String>[for (final WoParagraph p in d.withTextBoxes(d.paragraphs)) p.text];

void main() {
  const String o = woObjectCharacter;

  test('a picture in the line gets a paragraph below it', () {
    final WoHistory h = _document(<String>['a#', 'end']);
    final WoDocument d = h.document;
    d.ensureParaIds();
    final String before = _xml(d);
    d.apply(WoFormatParagraphs((paragraph: _ps(d)[0], offset: 0), (paragraph: _ps(d)[0], offset: 0),
        const WoParagraphSettings(alignment: 'center')));
    final WoTextPoint end = _caption(h, 0, 1, 'The lake');
    expect(_texts(d), <String>['a$o', 'Figure 1: The lake', 'end']);
    expect(end, (paragraph: _ps(d)[1], offset: 18));
    expect(d.formats.paragraphStyleName(_ps(d)[1]), 'caption');
    expect(d.formats.paragraphFormat(_ps(d)[0]).keepWithNext, isTrue);
    expect(d.formats.paragraphFormat(_ps(d)[1]).alignment, 'center');
    final WoField f = _ps(d)[1].fields.single;
    expect((f.instruction, f.start, f.end), (r'SEQ Figure \* ARABIC', 7, 8));
    h.undo();
    expect(_texts(d), <String>['a$o', 'end']);
    h.redo();
    expect(_texts(d)[1], 'Figure 1: The lake');
    expect(before, isNot(contains('SEQ')));
    expect(_texts(WoDocument.read(d.save()))[1], 'Figure 1: The lake');
  });

  test('later captions count on; every label for itself', () {
    final WoHistory h = _document(<String>['#', '#', '#']);
    final WoDocument d = h.document;
    _caption(h, 2, 0, 'last');
    _caption(h, 0, 0, 'first', label: 'Table');
    _caption(h, 0, 0, 'first');
    expect(_texts(d), <String>[o, 'Figure 1: first', 'Table 1: first', o, o, 'Figure 2: last']);
    _caption(h, 3, 0, '(middle)');
    expect(_texts(d).where((String t) => t.startsWith('F')), <String>['Figure 1: first', 'Figure 2 (middle)', 'Figure 3: last']);
    h.undo();
    expect(_texts(d).last, 'Figure 2: last');
    h.redo();
    expect(_texts(d).last, 'Figure 3: last');
  });

  test('after deleting one the numbers can be put right', () {
    final WoHistory h = _document(<String>['#', '#', 'x']);
    final WoDocument d = h.document;
    _caption(h, 1, 0, 'two');
    _caption(h, 0, 0, 'one');
    h.transact('Delete', () => h.apply(WoDeleteText((paragraph: _ps(d)[0], offset: 1), (paragraph: _ps(d)[2], offset: 0))));
    expect(d.captions.map((WoCaption c) => (c.sequence, c.label, c.shown, c.number)), <Object>[('Figure', 'Figure', '2', '1')]);
    final WoParagraph last = d.paragraphs.last;
    final WoTextPoint caret = h.transact('Update', () => h.updateCaptions((paragraph: last, offset: 1)));
    expect(caret, (paragraph: last, offset: 1));
    expect(_texts(d)[1], 'Figure 1: two');
    h.undo();
    expect(_texts(d)[1], 'Figure 2: two');
    h.redo();
    expect(() => d.apply(WoUpdateCaptions(caret)), throwsA(isA<WoDocxException>()));
  });

  test('ten captions: the caret moves with a longer number', () {
    final WoHistory h = _document(<String>['#']);
    for (int i = 0; i < 9; i++) {
      _caption(h, 0, 0, 'x');
    }
    expect(_caption(h, 0, 0, 'new').offset, 'Figure 1: new'.length);
    expect(_texts(h.document).last, 'Figure 10: x');
  });

  test('a table, above and below', () {
    final WoHistory h = _document(<String>['a', 'b']);
    final WoDocument d = h.document;
    h.transact('Table', () => h.apply(WoInsertTable(_ps(d)[0], 1, rows: 1, columns: 2)));
    final int cell = _ps(d).indexWhere((WoParagraph p) => d.cellOf(p) != null);
    _caption(h, cell, 0, 'above', label: 'Table', above: true);
    final WoParagraph above = d.paragraphs.firstWhere((WoParagraph p) => p.text.startsWith('Table'));
    expect(d.cellOf(above), isNull);
    expect(d.formats.paragraphFormat(above).keepWithNext, isTrue);
    expect(d.cellOf(_ps(d)[_ps(d).indexOf(above) + 1]), isNotNull);
    _caption(h, _ps(d).indexOf(above) + 1, 0, 'below', label: 'Table');
    final int below = _ps(d).indexWhere((WoParagraph p) => p.text == 'Table 2: below');
    expect(d.cellOf(_ps(d)[below - 1]), isNotNull);
  });

  test('a floating picture gets a text box below it', () {
    final WoHistory h = _document(<String>['ab#', '#']);
    final WoDocument d = h.document;
    d.apply(WoPlacePicture(_ps(d)[0], 2, const WoFloating(x: 300, y: 200, wrap: WoWrap.square)));
    _caption(h, 1, 0, 'in the line');
    final WoTextPoint end = _caption(h, 0, 2, 'floats');
    expect(_texts(d), <String>['ab$o$o', 'Figure 1: floats', o, 'Figure 2: in the line']);
    expect(d.textBoxOf(end.paragraph), isNotNull);
    expect(end.offset, 16);
    final WoObject box = d.objectAt(_ps(d)[0], 3)!;
    expect((box.width, box.floating!.x, box.floating!.y), (1440, 300, 200 + 720 + 90));
    expect(box.floating!.wrap, WoWrap.square);
    // both copies
    expect(RegExp('floats').allMatches(_xml(d)), hasLength(2));
    final WoDocument read = WoDocument.read(d.save());
    expect(_texts(read), _texts(d));
    h.undo();
    expect(_texts(d), <String>['ab$o', o, 'Figure 1: in the line']);
    h.redo();
    expect(_texts(d)[1], 'Figure 1: floats');
    // a caption before it: the number in both copies
    d.apply(WoSplitParagraph(_ps(d)[0], 0));
    _caption(h, 0, 0, 'top');
    expect(_texts(d)[2], 'ab$o$o');
    expect(RegExp(r'<w:t>2</w:t>').allMatches(_xml(d)), hasLength(2));
  });

  test('a text box with a later number: the caret is in the text that is shown', () {
    final WoHistory h = _document(<String>['#', '#']);
    final WoDocument d = h.document;
    _caption(h, 0, 0, 'one');
    d.apply(WoPlacePicture(_ps(d)[2], 0, const WoFloating()));
    final WoTextPoint end = _caption(h, 2, 0, 'two');
    expect(d.withTextBoxes(d.paragraphs).contains(end.paragraph), isTrue);
    expect((end.paragraph.text, end.offset), ('Figure 2: two', 13));
    expect(RegExp(r'<w:t>2</w:t>').allMatches(_xml(d)), hasLength(2));
    h.undo();
    h.redo();
    expect(_texts(d).last, 'Figure 2: two');
    h.transact('More', () => h.apply(WoInsertText(h.document.withTextBoxes(d.paragraphs).last, 13, '!')));
    expect(RegExp('two!').allMatches(_xml(d)), hasLength(2));
  });

  test('aligned floating pictures', () {
    final WoHistory h = _document(<String>['#']);
    final WoDocument d = h.document;
    d.apply(WoPlacePicture(_ps(d)[0], 0,
        const WoFloating(horizontalFrom: 'margin', horizontalAlign: 'right', verticalFrom: 'margin', verticalAlign: 'top')));
    _caption(h, 0, 0, '');
    final WoFloating f = d.objectAt(_ps(d)[0], 1)!.floating!;
    expect((f.horizontalAlign, f.verticalFrom, f.verticalAlign, f.y), ('right', 'margin', null, 810));
    expect(_texts(d)[1], 'Figure 1');
  });

  test('numbers that restart, repeat and have another format', () {
    final WoHistory h = _document(<String>['A', 'B']);
    final WoDocument d = h.document;
    void field(int p, String code) => d.apply(WoInsertField(_ps(d)[p], _ps(d)[p].text.length, code, result: '9'));
    field(0, r'SEQ x \* ROMAN');
    field(0, r'SEQ x \c');
    field(0, r'SEQ x \r 7');
    field(0, r'SEQ x');
    field(0, r'SEQ x \h');
    field(1, r'SEQ y \s 1');
    expect(d.captions.map((WoCaption c) => c.number), <String?>['I', '1', '7', '8', null, '1']);
  });

  test('refused outside the body, and without a label', () {
    final WoHistory h = _document(<String>['#']);
    final WoDocument d = h.document;
    expect(() => _caption(h, 0, 0, 'x', label: ' '), throwsA(isA<WoDocxException>()));
    final WoParagraph header = d.apply(WoInsertHeaderFooter(0, caret: (paragraph: d.paragraphs.first, offset: 0))).caret.paragraph;
    expect(d.canInsertCaption((paragraph: header, offset: 0)), isFalse);
    expect(() => h.transact('x', () => h.insertCaption((paragraph: header, offset: 0), label: 'Figure')), throwsA(isA<WoDocxException>()));
    expect(_texts(d), <String>[o]);
  });

  test('recorded as a tracked change', () {
    final WoHistory h = _document(<String>['#', 'end']);
    final WoDocument d = h.document;
    d.apply(WoSetTracking(true, caret: (paragraph: _ps(d)[0], offset: 0)));
    _caption(h, 0, 0, 'new');
    expect(_xml(d), contains('<w:ins '));
    expect(_texts(d)[1], 'Figure 1: new');
  });
}
