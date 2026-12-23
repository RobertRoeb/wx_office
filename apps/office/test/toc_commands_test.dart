// The commands for tables of contents, from the page to the document. Needs
// the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/text_edits.dart';
import 'package:wo_writer/src/commands/toc_edits.dart';

class Editor {
  // A text and headings, each on a page of its own.
  Editor(List<String> headings) {
    type('Text');
    for (final String heading in headings) {
      final WoTextPoint at = history.apply(WoInsertBreak.page(selection.caret.paragraph, selection.caret.offset)).caret;
      selection = (anchor: at, caret: at);
      type(heading);
      level(1);
    }
    final WoTextPoint start = (paragraph: document.paragraphs.first, offset: 0);
    selection = (anchor: start, caret: start);
  }

  final WoDocument document = WoDocument.blank();
  late final WoHistory history = WoHistory(document);
  late WoTextSelection selection =
      (anchor: (paragraph: document.paragraphs.first, offset: 0), caret: (paragraph: document.paragraphs.first, offset: 0));

  WoLayoutJob get layout {
    final WoLayoutJob job = WoLayoutJob(document);
    while (!job.step(1000)) {}
    return job;
  }

  WoViewSelection get view => (
        map: WoTextMap(layout.pages),
        anchor: WoTextPosition(selection.anchor.paragraph, selection.anchor.offset),
        caret: WoTextPosition(selection.caret.paragraph, selection.caret.offset),
      );

  void type(String text) => selection = woInsertText(history, view, text);
  void level(int level) => selection = woSetTocLevel(history, view, level) ?? selection;
  void insert({bool title = true, int levels = 3, bool pageNumbers = true}) => selection =
      woInsertToc(history, selection, title: title, levels: levels, pageNumbers: pageNumbers, layout: layout);
  WoTextSelection? update({bool numbersOnly = false}) {
    final WoTextSelection? after = woUpdateToc(history, selection, numbersOnly: numbersOnly, layout: layout);
    selection = after ?? selection;
    return after;
  }

  List<String> get texts => <String>[for (final WoParagraph p in document.paragraphs) p.text.replaceAll('\f', '')];
}

void main() {
  test('insert, change a heading, update, undo', () {
    final Editor e = Editor(<String>['One', 'Two']);
    final WoTextSelection before = e.selection;
    final String text = e.document.text;
    e.insert();
    expect(e.texts.take(5), <String>['Contents', 'One\t2', 'Two\t3', '', 'Text']);
    expect(e.selection.caret.paragraph.text, 'One\t2');
    e.history.undo();
    expect(e.document.text, text);
    expect(e.history.redo()!.caret.paragraph.text, 'One\t2');

    // typing in the last heading, then updating from there: the caret stays
    final WoTextPoint end = (paragraph: e.document.paragraphs.last, offset: e.document.paragraphs.last.text.length);
    e.selection = (anchor: end, caret: end);
    e.type(' more');
    final WoTextSelection typed = e.selection;
    expect(e.update(), typed);
    expect(e.texts[2], 'Two more\t3');
    expect(e.update(numbersOnly: true), isNull);
    expect(e.history.undoLabel, 'Update table of contents');
    e.history.undo();
    expect(e.texts[2], 'Two\t3');
    expect(before.caret.paragraph.text, 'Text');
  });

  test('inserting in a table of contents replaces it, in one step', () {
    final Editor e = Editor(<String>['One']);
    e.insert();
    e.insert(title: false, pageNumbers: false);
    expect(e.document.tablesOfContents, hasLength(1));
    expect(e.texts.take(3), <String>['One', '', 'Text']);
    e.selection = e.history.undo()!;
    expect(e.texts.first, 'Contents');
    e.selection = woRemoveToc(e.history, e.selection)!;
    expect(e.texts.first, 'Text');
    expect(e.selection.caret.paragraph.text, 'Text');
    expect(woRemoveToc(e.history, e.selection), isNull);
    expect(e.update(), isNull);
  });

  test('the level of a paragraph', () {
    final Editor e = Editor(<String>['One']);
    e.level(2);
    e.insert();
    expect(e.texts.take(3), <String>['Contents', 'Text\t1', 'One\t2']);
    e.selection = (anchor: (paragraph: e.document.paragraphs.elementAt(4), offset: 0), caret: (paragraph: e.document.paragraphs.elementAt(4), offset: 0));
    expect(e.selection.caret.paragraph.text, 'Text');
    e.level(0);
    e.update();
    expect(e.texts.take(4), <String>['Contents', 'One\t2', '', 'Text']);
  });
}
