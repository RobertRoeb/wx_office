// Comments: adding, answering, resolving, deleting.

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

void main() {
  late WoDocument d;
  final DateTime date = DateTime(2026, 5, 4, 13, 30);
  const WoCommentAuthor ada = (name: 'Ada', initials: 'A');
  const WoCommentAuthor bob = (name: 'Bob', initials: 'B');
  WoTextPoint at(int p, int offset) => (paragraph: d.paragraphs.elementAt(p), offset: offset);
  int index(WoDocument d, WoTextPoint p) => d.paragraphs.toList().indexOf(p.paragraph);
  List<String> threads(WoDocument d) => <String>[
        for (final WoCommentThread t in d.commentThreads)
          '${index(d, t.start)}.${t.start.offset}-${index(d, t.end)}.${t.end.offset} '
              '${<WoComment>[t.comment, ...t.replies].map((WoComment c) => '${c.author}:${c.text}').join(' > ')}'
              '${t.isResolved ? ' ok' : ''}',
      ];
  String add(int p1, int o1, int p2, int o2, String text) {
    d.apply(WoAddComment(at(p1, o1), at(p2, o2), text, author: ada, date: date));
    return d.commentThreads.firstWhere((WoCommentThread t) => t.comment.text == text).comment.id;
  }

  setUp(() {
    d = WoDocument.blank();
    d.apply(WoInsertText(at(0, 0).paragraph, 0, 'one two three'));
    d.apply(WoSplitParagraph(at(0, 0).paragraph, 7));
    d.apply(WoSplitParagraph(at(1, 0).paragraph, 0));
    d.apply(WoInsertText(at(1, 0).paragraph, 0, 'mid'));
  });

  test('add, answer, resolve, change, save and read', () {
    expect(d.hasComments, isFalse);
    final String a = add(0, 4, 0, 7, 'Why?\nReally');
    add(0, 0, 2, 3, 'all');
    d.apply(WoReplyToComment(a, 'Because', author: bob, date: date));
    d.apply(WoReplyToComment(a, 'Fine', author: ada, date: date));
    d.apply(WoResolveComment(a));
    expect(threads(d), <String>['0.0-2.3 Ada:all', '0.4-0.7 Ada:Why?\nReally > Bob:Because > Ada:Fine ok']);
    final String reply = d.commentThread(a)!.replies.first.id;
    d.apply(WoSetCommentText(reply, 'Since'));
    d.apply(WoSetCommentText(a, 'What?'));
    expect(d.commentThread(reply)!.comment.id, a);
    final WoDocument read = WoDocument.read(d.save());
    expect(threads(read), <String>['0.0-2.3 Ada:all', '0.4-0.7 Ada:What? > Bob:Since > Ada:Fine ok']);
    expect(read.commentThreads.last.comment.date, date);
    expect(read.text, 'one two\nmid\n three');
    d.apply(WoResolveComment(reply, resolved: false));
    expect(d.commentThread(a)!.isResolved, isFalse);
  });

  test('every step undone and done again', () {
    final WoHistory h = WoHistory(d);
    final List<List<String>> states = <List<String>>[threads(d)];
    void step(WoEdit edit) {
      h.apply(edit);
      states.add(threads(d));
    }

    step(WoAddComment(at(0, 2), at(1, 1), 'x', author: ada, date: date));
    final String id = d.commentThreads.single.comment.id;
    step(WoReplyToComment(id, 'y', author: bob, date: date));
    step(WoResolveComment(id));
    step(WoSetCommentText(id, 'z'));
    step(WoDeleteComment(d.commentThread(id)!.replies.single.id));
    step(WoDeleteComment(id));
    expect(states.map((List<String> s) => s.join()), <String>[
      '', '0.2-1.1 Ada:x', '0.2-1.1 Ada:x > Bob:y', '0.2-1.1 Ada:x > Bob:y ok', '0.2-1.1 Ada:z > Bob:y ok', //
      '0.2-1.1 Ada:z ok', '',
    ]);
    expect(d.hasComments, isFalse);
    for (int i = states.length - 2; i >= 0; i--) {
      h.undo();
      expect(threads(d), states[i]);
    }
    for (int i = 1; i < states.length; i++) {
      h.redo();
      expect(threads(d), states[i]);
    }
  });

  test('typing and deleting around comments', () {
    add(0, 4, 0, 7, 'x');
    d.apply(WoInsertText(at(0, 0).paragraph, 0, '>'));
    d.apply(WoInsertText(at(0, 0).paragraph, 6, '-'));
    expect(threads(d), <String>['0.5-0.9 Ada:x']);
    // a part of the text
    final WoChange part = d.apply(WoDeleteText(at(0, 7), at(1, 1)));
    expect((d.text, threads(d).single), ('>one t-id\n three', '0.5-0.7 Ada:x'));
    // all of it: the comment goes
    final WoChange all = d.apply(WoDeleteText(at(0, 4), at(0, 7)));
    expect((d.text, d.hasComments), ('>oneid\n three', false));
    all.undo();
    part.undo();
    expect(threads(d), <String>['0.5-0.9 Ada:x']);
  });

  test('the end of a comment in a paragraph that is deleted', () {
    add(0, 4, 1, 2, 'x');
    d.apply(WoDeleteText(at(0, 6), at(2, 2)));
    expect((d.text, threads(d).single), ('one twhree', '0.4-0.6 Ada:x'));
    // the start
    d.apply(WoSplitParagraph(at(0, 0).paragraph, 5));
    expect(threads(d).single, '0.4-1.1 Ada:x');
    d.apply(WoDeleteText(at(0, 2), at(1, 0)));
    expect((d.text, threads(d).single), ('onwhree', '0.2-0.3 Ada:x'));
  });

  test('in an empty paragraph, beside links; not in a note', () {
    d.apply(WoSplitParagraph(at(2, 0).paragraph, 0));
    add(2, 0, 2, 0, 'empty');
    final WoParagraph typed = d.apply(WoInsertText(at(2, 0).paragraph, 0, 'a')).caret.paragraph;
    expect(typed.runs.firstWhere((WoRun r) => r.text == 'a').properties.fontSize, isNull);
    d.apply(WoSetLink(at(0, 0).paragraph, 4, 7, url: 'https://x.org'));
    add(0, 4, 0, 7, 'link');
    expect(threads(d).first, '0.4-0.7 Ada:link');
    expect(d.linksOf(at(0, 0).paragraph).single.url, 'https://x.org');
    // text copied leaves the comments
    final WoFragment f = d.copyFragment(at(0, 0), at(0, 7));
    d.apply(WoInsertFragment(at(1, 0).paragraph, 0, f));
    expect(d.commentThreads, hasLength(2));
    final WoTextPoint note = d.apply(WoInsertNote(at(1, 0).paragraph, 0, WoNoteKind.footnote)).caret;
    expect(() => d.apply(WoAddComment(note, note, 'x', author: ada, date: date)), throwsA(isA<WoDocxException>()));
    expect(d.commentThreads, hasLength(2));
  });
}
