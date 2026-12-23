// Finding and replacing: the way from match to match, and the caret after a
// replacement. Needs the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_writer/src/commands/find_edits.dart';

void main() {
  late WoDocument document;
  late WoHistory history;
  WoTextPoint at(int paragraph, int offset) => (paragraph: document.paragraphs.elementAt(paragraph), offset: offset);
  WoTextSelection sel(int paragraph, int start, int end) => (anchor: at(paragraph, start), caret: at(paragraph, end));
  WoSearchResult search(String text) => WoSearchResult(document, WoSearch(text), document.paragraphs);
  List<String> texts() => <String>[for (final WoParagraph p in document.paragraphs) p.text];

  setUp(() {
    document = WoDocument.blank();
    history = WoHistory(document);
    WoTextPoint caret = at(0, 0);
    for (final String text in <String>['a cat, a cat', 'dog', 'Cat']) {
      if (text != 'a cat, a cat') caret = history.apply(WoSplitParagraph(caret.paragraph, caret.offset)).caret;
      caret = history.apply(WoInsertText(caret.paragraph, caret.offset, text)).caret;
    }
  });

  test('from match to match, around the end', () {
    final WoSearchResult r = search('cat');
    expect(r.matches, hasLength(3));
    expect(r.byParagraph.length, 2);
    expect(r.selectionOf(1), sel(0, 9, 12));
    expect(r.indexOf(sel(0, 9, 12)), 1);
    expect(r.indexOf(sel(0, 12, 9)), 1, reason: 'selected backwards');
    expect(r.indexOf(sel(0, 9, 11)), -1);
    // from a caret
    expect(r.next(sel(0, 0, 0)), 0);
    expect(r.next(sel(0, 3, 3)), 1);
    expect(r.next(sel(1, 0, 0)), 2);
    expect(r.next(sel(1, 0, 0), back: true), 1);
    expect(r.next(sel(0, 0, 0), back: true), 2);
    // from a match
    expect(r.next(sel(0, 2, 5)), 1);
    expect(r.next(sel(0, 2, 5), including: true), 0);
    expect(r.next(sel(2, 0, 3)), 0);
    expect(r.next(sel(0, 2, 5), back: true), 2);
    expect(search('bird').next(sel(0, 0, 0)), -1);
  });

  test('replace one, then the next', () {
    final WoTextSelection after = woReplaceMatch(history, sel(0, 2, 5), search('cat'), 0, 'cat and cat');
    expect(texts().first, 'a cat and cat, a cat');
    // not in the replacement
    final WoSearchResult r = search('cat');
    expect(r.selectionOf(r.next(after)), sel(0, 17, 20));
    expect(history.undoLabel, 'Replace');
    expect(history.undo(), sel(0, 2, 5));
  });

  test('replace all: one step, the caret stays in its text', () {
    WoTextSelection? after = woReplaceAll(history, sel(0, 7, 7), search('cat'), 'bird');
    expect(texts(), <String>['a bird, a bird', 'dog', 'Bird']);
    expect(after, sel(0, 8, 8));
    expect(history.undoLabel, 'Replace all');
    expect(history.undo(), sel(0, 7, 7));
    expect(texts(), <String>['a cat, a cat', 'dog', 'Cat']);
    after = woReplaceAll(history, sel(0, 9, 12), search('cat'), '');
    expect(after, sel(0, 6, 6));
    history.undo();
    after = woReplaceAll(history, sel(1, 1, 1), search('cat'), 'x');
    expect(after, sel(1, 1, 1));
    expect(woReplaceAll(history, sel(0, 0, 0), search('cat'), 'x'), isNull);
  });
}
