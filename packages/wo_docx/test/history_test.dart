import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

import 'edit_test.dart' as e;

WoTextPoint point(WoParagraph p, int offset) => (paragraph: p, offset: offset);

void main() {
  test('a transaction of several edits undoes and redoes as one', () {
    final WoDocument d = e.doc(e.mixed);
    final String original = e.bodyXml(d);
    final WoHistory h = WoHistory(d);
    expect(h.canUndo, isFalse);
    expect(h.isModified, isFalse);
    final WoParagraph p = d.body.paragraphs.first;
    final WoTextSelection before = (anchor: point(p, 2), caret: point(p, 6));
    h.transact('Enter', () {
      final WoChange c = h.apply(WoDeleteText(point(p, 2), point(p, 6)));
      h.apply(WoSplitParagraph(c.caret.paragraph, c.caret.offset));
    }, selection: before);
    expect(e.texts(d), <String>['bo', 'lain']);
    expect(h.canUndo, isTrue);
    expect(h.undoLabel, 'Enter');
    expect(h.isModified, isTrue);
    final String edited = e.bodyXml(d);

    final WoTextSelection? undone = h.undo();
    expect(e.bodyXml(d), original);
    expect(undone, before);
    expect(h.isModified, isFalse);
    expect(h.canUndo, isFalse);
    expect(h.redoLabel, 'Enter');

    final WoTextSelection? redone = h.redo();
    expect(e.bodyXml(d), edited);
    expect(redone!.caret.paragraph.text, 'lain');
    expect(redone.caret.offset, 0);
    expect(h.isModified, isTrue);
  });

  test('a failing transaction changes nothing', () {
    final WoDocument d = e.doc(e.mixed);
    final String original = e.bodyXml(d);
    final WoHistory h = WoHistory(d);
    final WoParagraph p = d.body.paragraphs.first;
    expect(
        () => h.transact('Bad', () {
              h.apply(WoInsertText(p, 0, 'x'));
              h.apply(WoInsertText(p, 99, 'y'));
            }),
        throwsA(isA<WoDocxException>()));
    expect(e.bodyXml(d), original);
    expect(h.canUndo, isFalse);
    expect(h.isModified, isFalse);
  });

  test('transactions with the same key merge, not across a save', () {
    final WoDocument d = e.doc(e.plain);
    final WoHistory h = WoHistory(d);
    WoParagraph p = d.body.paragraphs.first;
    for (final String c in <String>['a', 'b', 'c']) {
      final int offset = p.text.length;
      h.transact('Typing', () => p = h.apply(WoInsertText(p, offset, c)).caret.paragraph, mergeKey: 'typing');
    }
    expect(p.text, 'Hello worldabc');
    final int version = h.version;
    h.markSaved();
    expect(h.isModified, isFalse);
    h.transact('Typing', () => p = h.apply(WoInsertText(p, p.text.length, 'd')).caret.paragraph, mergeKey: 'typing');
    expect(h.isModified, isTrue);
    expect(h.version, isNot(version));
    // the typing after the save is undone alone, back to the saved state
    h.undo();
    expect(e.texts(d), <String>['Hello worldabc']);
    expect(h.isModified, isFalse);
    h.undo();
    expect(e.texts(d), <String>['Hello world']);
    expect(h.isModified, isTrue);
    expect(h.canUndo, isFalse);
  });

  test('typing merges only where the caret was left', () {
    final WoDocument d = e.doc(e.plain);
    final WoHistory h = WoHistory(d);
    WoTextSelection at(WoParagraph p, int offset) => (anchor: point(p, offset), caret: point(p, offset));
    WoParagraph p = d.body.paragraphs.first;
    // "ab" at the end, then "c" at the start (the caret was moved)
    for (final (String, int) c in <(String, int)>[('a', 11), ('b', 12), ('c', 0), ('d', 1)]) {
      h.transact('Typing', () => p = h.apply(WoInsertText(p, c.$2, c.$1)).caret.paragraph,
          selection: at(p, c.$2), mergeKey: 'typing');
    }
    expect(p.text, 'cdHello worldab');
    h.undo();
    expect(e.texts(d), <String>['Hello worldab']);
    h.undo();
    expect(e.texts(d), <String>['Hello world']);
    expect(h.canUndo, isFalse);
  });

  test('a new edit after undo drops the redo; the saved state may become unreachable', () {
    final WoDocument d = e.doc(e.plain);
    final WoHistory h = WoHistory(d);
    WoParagraph p() => d.body.paragraphs.first;
    h.apply(WoInsertText(p(), 0, '1'), label: 'one');
    h.markSaved();
    h.undo();
    expect(h.isModified, isTrue);
    h.apply(WoInsertText(p(), 0, '2'), label: 'two');
    expect(h.canRedo, isFalse);
    expect(h.isModified, isTrue);
    h.undo();
    expect(e.texts(d), <String>['Hello world']);
    expect(h.isModified, isTrue);
  });

  test('listeners hear transactions, undo, redo and saving', () {
    final WoDocument d = e.doc(e.plain);
    final WoHistory h = WoHistory(d);
    int calls = 0;
    void listener() => calls++;
    h.addListener(listener);
    h.apply(WoInsertText(d.body.paragraphs.first, 0, 'x'));
    h.undo();
    h.redo();
    h.markSaved();
    expect(calls, 4);
    // an empty transaction is no step
    h.transact('Nothing', () {});
    expect(calls, 4);
    expect(h.undoLabel, '');
    h.removeListener(listener);
    h.undo();
    expect(calls, 4);
  });

  test('transactions do not nest', () {
    final WoHistory h = WoHistory(e.doc(e.plain));
    expect(() => h.transact('a', () => h.transact('b', () {})), throwsStateError);
    expect(h.canUndo, isFalse);
  });
}
