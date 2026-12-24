// Footnotes and endnotes: the map of their text and the commands. Needs the
// Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/note_edits.dart';
import 'package:wo_writer/src/commands/text_edits.dart';

void main() {
  late WoDocument document;
  late WoHistory history;
  List<WoPage> pages() {
    final WoLayoutJob job = WoLayoutJob(document);
    while (!job.step(1000)) {}
    return job.pages;
  }

  WoViewSelection at(WoTextMap map, WoTextPoint a, [WoTextPoint? b]) => (
        map: map,
        anchor: WoTextPosition(a.paragraph, a.offset),
        caret: WoTextPosition((b ?? a).paragraph, (b ?? a).offset),
      );
  WoTextPoint body(int p, int offset) => (paragraph: document.paragraphs.elementAt(p), offset: offset);

  setUp(() {
    document = WoDocument.blank();
    history = WoHistory(document);
    history.apply(WoInsertText(document.paragraphs.first, 0, 'one two'));
    history.apply(WoInsertBreak.page(document.paragraphs.first, 7));
    history.apply(WoInsertText(document.paragraphs.last, 0, 'three'));
  });

  test('insert and edit; from note to note over the pages', () {
    final WoTextSelection first = woInsertNote(history, at(WoTextMap(pages()), body(0, 0), body(0, 3)), WoNoteKind.footnote);
    expect(document.paragraphs.first.text.substring(0, 5), 'one$woObjectCharacter ');
    WoTextMap map = WoTextMap.notes(pages(), WoNoteKind.footnote);
    final WoTextSelection typed = woInsertText(history, at(map, first.caret), 'first');
    woInsertNote(history, at(WoTextMap(pages()), (paragraph: document.paragraphs.last, offset: 5)), WoNoteKind.footnote);
    final List<WoPage> now = pages();
    map = WoTextMap.notes(now, WoNoteKind.footnote);
    expect(map.paragraphs.map((WoParagraph p) => p.text), <String>['$woObjectCharacter first', '$woObjectCharacter ']);
    // down goes to the note on the next page, up comes back
    final WoTextPosition start = WoTextPosition(map.paragraphs.first, 2);
    expect(map.caretRect(start)!.page, 0);
    final WoTextPosition? below = map.lineBelow(start, map.caretRect(start)!.x);
    expect(below?.paragraph, map.paragraphs.last);
    expect(map.caretRect(below!)!.page, 1);
    expect(map.lineAbove(below, 2000)?.paragraph, map.paragraphs.first);
    expect(map.lineBelow(below, 2000), isNull);
    // a click there, and the selection
    final WoCaretRect rect = map.caretRect(start)!;
    expect(map.positionAt(0, rect.x, rect.y + 50), start);
    expect(map.selectionRects(start, WoTextPosition(start.paragraph, 7), 0), hasLength(1));
    expect(map.selectionRects(start, WoTextPosition(start.paragraph, 7), 1), isEmpty);
    // the line above the notes is no text
    expect(map.positionAt(0, 2000, 0)?.paragraph, map.paragraphs.first);
    // the body knows nothing of them
    expect(WoTextMap(now).contains(map.paragraphs.first), isFalse);
    // Enter in a note, then undo everything
    final WoTextSelection split = woNewParagraph(history, at(map, typed.caret));
    expect(document.noteOf(split.caret.paragraph)!.paragraphs, hasLength(2));
    for (int i = 0; i < 4; i++) {
      history.undo();
    }
    expect(document.noteReferences, isEmpty);
  });

  test('not in notes: notes and breaks', () {
    final WoTextSelection note = woInsertNote(history, at(WoTextMap(pages()), body(0, 3)), WoNoteKind.endnote);
    final WoViewSelection selection = at(WoTextMap.notes(pages(), WoNoteKind.endnote), note.caret);
    expect(() => woInsertNote(history, selection, WoNoteKind.footnote), throwsA(isA<WoDocxException>()));
    expect(() => woInsertBreak(history, selection, WoBreakKind.page), throwsA(isA<WoDocxException>()));
    // Backspace at the start does not leave the note
    expect(document.noteReferences, hasLength(1));
  });

  test('deleting the reference while typing over it takes the note out', () {
    woInsertNote(history, at(WoTextMap(pages()), body(0, 3)), WoNoteKind.footnote);
    woInsertText(history, at(WoTextMap(pages()), body(0, 1), body(0, 5)), 'X');
    expect(document.paragraphs.first.text, startsWith('oXtwo'));
    expect(WoTextMap.notes(pages(), WoNoteKind.footnote).start, isNull);
    history.undo();
    expect(document.noteReferences, hasLength(1));
  });
}
