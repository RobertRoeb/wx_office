// Inserting, deleting and copying footnotes and endnotes.

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

void main() {
  late WoDocument d;
  WoParagraph p([int i = 0]) => d.paragraphs.elementAt(i);
  WoTextPoint at(int offset, [int i = 0]) => (paragraph: p(i), offset: offset);
  List<String> notes(WoDocument d) => <String>[
        for (final WoNoteReference r in d.noteReferences)
          '${r.offset}:${r.mark}:${d.note(r.kind, r.id)!.paragraphs.map((WoParagraph p) => p.text).join('|')}',
      ];
  const String o = woObjectCharacter;

  setUp(() {
    d = WoDocument.blank();
    d.apply(WoInsertText(p(), 0, 'one two'));
  });

  test('insert, type in the note, save, undo', () {
    final WoChange a = d.apply(WoInsertNote(p(), 7, WoNoteKind.footnote));
    expect(d.noteOf(a.caret.paragraph)!.kind, WoNoteKind.footnote);
    expect(a.caret.offset, 2);
    final WoChange typed = d.apply(WoInsertText(a.caret.paragraph, 2, 'last'));
    final WoChange b = d.apply(WoInsertNote(p(), 3, WoNoteKind.footnote, text: 'first'));
    d.apply(WoInsertNote(p(), 0, WoNoteKind.endnote, text: 'end'));
    expect(p().text, '${o}one$o two$o');
    expect(notes(d), <String>['0:i:$o end', '4:1:$o first', '9:2:$o last']);
    expect(d.referenceTo(d.noteOf(b.caret.paragraph)!)!.offset, 4);
    expect(d.sectionIndexOf(b.caret.paragraph), 0);

    final WoDocument read = WoDocument.read(d.save());
    expect(notes(read), notes(d));
    final WoNote note = read.note(WoNoteKind.footnote, read.noteReferences.last.id)!;
    expect(read.formats.paragraphStyleName(note.paragraphs.single), 'footnote text');
    expect(read.formats.runFormat(note.paragraphs.single, note.paragraphs.single.runs.first).verticalAlign, 'superscript');
    expect(read.formats.runFormat(note.paragraphs.single, note.paragraphs.single.runs.last).fontSize, 20);
    expect(read.noteSeparator(WoNoteKind.footnote), isNotNull);
    expect(read.noteSeparator(WoNoteKind.endnote, continued: true), isNotNull);
    expect(typed.isUndone, isFalse);
  });

  test('undo and redo; a deleted reference takes its note with it', () {
    final WoChange a = d.apply(WoInsertNote(p(), 3, WoNoteKind.footnote, text: 'x'));
    final String id = d.noteReferences.single.id;
    a.undo();
    expect((d.text, d.noteReferences.length, d.note(WoNoteKind.footnote, id)), ('one two', 0, null));
    expect(a.caret.offset, 3);
    a.redo();
    expect(notes(d), <String>['3:1:$o x']);
    final WoChange gone = d.apply(WoDeleteText(at(2), at(5)));
    expect((d.text, d.note(WoNoteKind.footnote, id)), ('ontwo', null));
    gone.undo();
    expect(notes(d), <String>['3:1:$o x']);
    gone.redo();
    expect(d.note(WoNoteKind.footnote, id), isNull);
    // the next one is not that again after undo of all
    gone.undo();
    a.undo();
    expect(d.text, 'one two');
  });

  test('typing beside the reference is not superscript', () {
    d.apply(WoInsertNote(p(), 3, WoNoteKind.footnote));
    d.apply(WoInsertText(p(), 4, 'x'));
    expect((p().text, d.formats.runFormat(p(), p().runs.elementAt(2)).verticalAlign), ('one${o}x two', null));
    final WoParagraph note = d.note(WoNoteKind.footnote, d.noteReferences.single.id)!.paragraphs.single;
    final WoParagraph typed = d.apply(WoInsertText(note, 1, 'y')).caret.paragraph;
    expect((typed.text, d.formats.runFormat(typed, typed.runs.elementAt(1)).verticalAlign), ('${o}y ', null));
  });

  test('only in the body', () {
    final WoChange a = d.apply(WoInsertNote(p(), 3, WoNoteKind.footnote));
    expect(() => d.apply(WoInsertNote(a.caret.paragraph, 1, WoNoteKind.footnote)), throwsA(isA<WoDocxException>()));
    expect(d.noteReferences, hasLength(1));
  });

  test('copied with the text', () {
    final WoChange a = d.apply(WoInsertNote(p(), 3, WoNoteKind.footnote, text: 'note'));
    d.apply(WoSetLink(a.caret.paragraph, 2, 6, url: 'https://x.org'));
    d.apply(WoInsertNote(p(), 0, WoNoteKind.endnote, text: 'end'));
    final WoFragment f = d.copyFragment(at(2), at(8));
    expect(f.text, 'ne$o tw');
    // here
    final WoChange pasted = d.apply(WoInsertFragment(p(), 9, f));
    expect(notes(d), <String>['0:i:$o end', '4:1:$o note', '11:2:$o note']);
    expect(d.noteReferences.map((WoNoteReference r) => r.id).toSet(), hasLength(2));
    pasted.undo();
    expect(notes(d), hasLength(2));
    // in another document
    final WoDocument other = WoDocument.blank();
    other.apply(WoInsertFragment(other.paragraphs.first, 0, WoFragment.fromXml(f.toXml())));
    final WoDocument read = WoDocument.read(other.save());
    expect(notes(read), <String>['2:1:$o note']);
    final WoParagraph note = read.note(WoNoteKind.footnote, read.noteReferences.single.id)!.paragraphs.single;
    expect(read.linksOf(note).single.url, 'https://x.org');
    expect(read.formats.paragraphStyleName(note), 'footnote text');
    // not in a note
    final WoParagraph in1 = d.note(WoNoteKind.footnote, d.noteReferences.last.id)!.paragraphs.single;
    d.apply(WoInsertFragment(in1, 2, f));
    expect(notes(d).last, contains('ne twnote'));
  });

  test('cut and pasted, the note is new', () {
    d.apply(WoInsertNote(p(), 3, WoNoteKind.footnote, text: 'note'));
    final WoHistory history = WoHistory(d);
    history.transact('move', () {
      final WoFragment f = d.copyFragment(at(0), at(4));
      history.apply(WoDeleteText(at(0), at(4)));
      history.apply(WoInsertFragment(p(), 4, f));
    });
    expect(p().text, ' twoone$o');
    expect(notes(d), <String>['7:1:$o note']);
    history.undo();
    expect((p().text, notes(d).single), ('one$o two', '3:1:$o note'));
    history.redo();
    expect(notes(d), <String>['7:1:$o note']);
  });
}
