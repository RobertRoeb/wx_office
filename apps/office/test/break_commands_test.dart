// The commands for breaks and columns, from the selection of the view to the
// document. Needs the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/text_edits.dart';

class Editor {
  Editor(List<String> lines) {
    WoTextPoint at = (paragraph: document.body.paragraphs.first, offset: 0);
    for (final String line in lines) {
      at = history.apply(WoInsertText(at.paragraph, at.offset, line)).caret;
      if (line != lines.last) at = history.apply(WoSplitParagraph(at.paragraph, at.offset)).caret;
    }
    select(0, 0, 0, 0);
  }

  final WoDocument document = WoDocument.blank();
  late final WoHistory history = WoHistory(document);
  late WoTextSelection selection;

  void select(int p1, int o1, int p2, int o2) => selection = (
        anchor: (paragraph: document.paragraphs.elementAt(p1), offset: o1),
        caret: (paragraph: document.paragraphs.elementAt(p2), offset: o2),
      );

  void run(WoTextSelection? Function(WoHistory history, WoViewSelection selection) edit) {
    selection = edit(history, (
          map: WoTextMap(woLayoutDocument(document).pages),
          anchor: WoTextPosition(selection.anchor.paragraph, selection.anchor.offset),
          caret: WoTextPosition(selection.caret.paragraph, selection.caret.offset),
        )) ??
        selection;
  }

  // The text, with the columns of every section and how it starts.
  String get text => <String>[
        for (final WoSection s in document.sections)
          '${s.properties.startType} ${s.properties.columns}: '
              '${<String>[for (final WoBlock b in s.blocks) b is WoParagraph ? b.text : 'table'].join('/')}',
      ].join(' | ').replaceAll('\f', r'\f').replaceAll('\x0E', r'\c');

  // The paragraphs and offsets of the selection.
  String get at {
    final List<WoParagraph> all = document.paragraphs.toList();
    String of(WoTextPoint p) => '${all.indexOf(p.paragraph)}:${p.offset}';
    return selection.anchor == selection.caret ? of(selection.caret) : '${of(selection.anchor)}-${of(selection.caret)}';
  }
}

void main() {
  test('breaks', () {
    for (final (WoBreakKind kind, String text, String at) in <(WoBreakKind, String, String)>[
      (WoBreakKind.page, r'nextPage 1: ab/\f/cd', '2:0'),
      (WoBreakKind.column, r'nextPage 1: ab/\ccd', '1:1'),
      (WoBreakKind.sectionNextPage, 'nextPage 1: ab | nextPage 1: cd', '1:0'),
      (WoBreakKind.sectionContinuous, 'nextPage 1: ab | continuous 1: cd', '1:0'),
    ]) {
      final Editor e = Editor(<String>['abXXcd'])..select(0, 2, 0, 4);
      e.run((WoHistory h, WoViewSelection s) => woInsertBreak(h, s, kind));
      expect(e.text, text);
      expect(e.at, at);
      // one step
      e.history.undo();
      expect(e.text, 'nextPage 1: abXXcd');
    }
  });

  test('a blank page', () {
    final Editor e = Editor(<String>['ab', 'cd'])..select(1, 0, 1, 0);
    e.run((WoHistory h, WoViewSelection s) => woInsertBreak(h, s, WoBreakKind.page, blankPage: true));
    expect(e.text, r'nextPage 1: ab/\f/\f/cd');
    expect(woLayoutDocument(e.document).pages, hasLength(3));
    expect(e.at, '3:0');
  });

  test('columns for the section of the caret', () {
    final Editor e = Editor(<String>['a', 'b', 'c']);
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 2));
    expect(e.text, 'nextPage 2: a/b/c');
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 1));
    expect(e.text, 'nextPage 1: a/b/c');
  });

  test('columns for selected paragraphs', () {
    final Editor e = Editor(<String>['a', 'bb', 'cc', 'd'])..select(2, 1, 1, 1);
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 2));
    expect(e.text, 'nextPage 1: a | continuous 2: bb/cc | continuous 1: d');
    expect(e.at, '2:1-1:1');
    e.history.undo();
    expect(e.text, 'nextPage 1: a/bb/cc/d');
    // the start, the end and all of the text
    e.select(0, 0, 1, 2);
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 3));
    expect(e.text, 'nextPage 3: a/bb | continuous 1: cc/d');
    e.history.undo();
    e.select(3, 0, 3, 1);
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 3));
    expect(e.text, 'nextPage 1: a/bb/cc | continuous 3: d');
    e.history.undo();
    e.select(0, 0, 3, 1);
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 2));
    expect(e.text, 'nextPage 2: a/bb/cc/d');
  });

  test('columns behind a table; no breaks in one', () {
    final Editor e = Editor(<String>['a', 'b']);
    e.history.apply(WoInsertTable(e.document.paragraphs.last, 0, rows: 1, columns: 1));
    e.select(2, 0, 2, 1);
    e.run((WoHistory h, WoViewSelection s) => woSetColumns(h, s, 2));
    expect(e.text, 'nextPage 1: a/table/ | continuous 2: b');
    e.select(1, 0, 1, 0);
    expect(() => e.run((WoHistory h, WoViewSelection s) => woInsertBreak(h, s, WoBreakKind.page)),
        throwsA(isA<WoDocxException>()));
  });
}
