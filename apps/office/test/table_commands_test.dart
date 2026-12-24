// The editing commands of the writer in tables, from the selection of the
// view to the document. Needs the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/table_edits.dart';
import 'package:wo_writer/src/commands/text_edits.dart';

// A document with a selection, as the view keeps it.
class Editor {
  Editor() {
    history = WoHistory(document);
    final WoParagraph first = document.body.paragraphs.first;
    selection = (anchor: (paragraph: first, offset: 0), caret: (paragraph: first, offset: 0));
  }

  final WoDocument document = WoDocument.blank();
  late final WoHistory history;
  late WoTextSelection selection;

  WoViewSelection get view => (
        map: WoTextMap(woLayoutDocument(document).pages),
        anchor: WoTextPosition(selection.anchor.paragraph, selection.anchor.offset),
        caret: WoTextPosition(selection.caret.paragraph, selection.caret.offset),
      );

  // Runs [edit]; false if it did nothing.
  bool run(WoTextSelection? Function(WoHistory history, WoViewSelection selection) edit) {
    final WoTextSelection? after = edit(history, view);
    if (after != null) selection = after;
    return after != null;
  }

  void type(String text) => run((WoHistory h, WoViewSelection s) => woInsertText(h, s, text));

  bool tab({bool back = false}) {
    final WoTextSelection? next = woNextCell(document, view, back: back);
    if (next != null) selection = next;
    return next != null;
  }

  void select(int r1, int c1, int r2, int c2) => selection = (
        anchor: (paragraph: cell(r1, c1).paragraphs.first, offset: 0),
        caret: (paragraph: cell(r2, c2).paragraphs.last, offset: cell(r2, c2).paragraphs.last.text.length),
      );

  WoTable get table => document.body.blocks.whereType<WoTable>().first;
  WoTableCell cell(int r, int c) => table.rows[r].cells[c];

  String get text => <String>[
        for (final WoTableRow row in table.rows)
          <String>[
            for (final WoTableCell cell in row.cells) cell.paragraphs.map((WoParagraph p) => p.text).join('/'),
          ].join('|'),
      ].join('\n');
}

// A table of 2 × 3 with the letters a to f typed into it.
Editor filled() {
  final Editor e = Editor();
  e.run((WoHistory h, WoViewSelection s) => woInsertTable(h, s, rows: 2, columns: 3));
  for (final String c in 'abcdef'.split('')) {
    e.type(c);
    e.tab();
  }
  expect(e.text, 'a|b|c\nd|e|f');
  return e;
}

void main() {
  test('Tab goes from cell to cell and selects the text', () {
    final Editor e = filled();
    expect(e.tab(), isFalse); // the last cell
    expect(e.tab(back: true), isTrue);
    expect((e.selection.anchor.offset, e.selection.caret.offset, e.selection.caret.paragraph.text), (0, 1, 'e'));
    e.type('X');
    expect(e.text, 'a|b|c\nd|X|f');
  });

  test('Backspace and Delete do not join cells, nor a table and the text after it', () {
    final Editor e = filled();
    e.selection = (anchor: (paragraph: e.cell(1, 0).paragraphs.first, offset: 0), caret: (paragraph: e.cell(1, 0).paragraphs.first, offset: 0));
    expect(e.run(woDeleteBackward), isFalse);
    e.selection = (anchor: (paragraph: e.cell(0, 0).paragraphs.first, offset: 1), caret: (paragraph: e.cell(0, 0).paragraphs.first, offset: 1));
    expect(e.run(woDeleteForward), isFalse);
    final WoParagraph after = e.document.body.paragraphs.last;
    e.selection = (anchor: (paragraph: after, offset: 0), caret: (paragraph: after, offset: 0));
    expect(e.run(woDeleteBackward), isFalse);
    expect(e.text, 'a|b|c\nd|e|f');
  });

  test('a block of cells: copied, deleted, typed over', () {
    Editor e = filled();
    e.select(0, 0, 1, 1);
    expect(woSelectedText(e.view), 'a\tb\nd\te');
    e.run(woDeleteForward);
    expect(e.text, '||c\n||f');
    e.history.undo();
    expect(e.text, 'a|b|c\nd|e|f');
    // from the lower right to the upper left corner
    e = filled();
    e.select(1, 1, 0, 0);
    e.type('new');
    expect(e.text, 'new||c\n||f');
    e.history.undo();
    expect(e.text, 'a|b|c\nd|e|f');
  });

  test('a block of cells: formatting, lists, styles', () {
    final Editor e = filled();
    e.select(0, 1, 1, 1);
    e.run((WoHistory h, WoViewSelection s) => woFormatText(h, s, const WoCharacterFormat(bold: true)));
    bool bold(int r, int c) {
      final WoParagraph p = e.cell(r, c).paragraphs.first;
      return e.document.formats.runFormat(p, p.runs.first).bold;
    }

    expect(<bool>[bold(0, 0), bold(0, 1), bold(0, 2), bold(1, 0), bold(1, 1)], <bool>[false, true, false, false, true]);
    // the same cells are selected still, and the ribbon shows them bold
    expect(woSelectedCells(e.document, e.view)!.cells, hasLength(2));
    expect(woFormatOf(e.document, e.view).bold, isTrue);
    e.run((WoHistory h, WoViewSelection s) => woFormatParagraphs(h, s, const WoParagraphSettings(alignment: 'center')));
    expect(woParagraphFormatOf(e.document, e.view).alignment, 'center');
    expect(e.document.formats.paragraphFormat(e.cell(0, 0).paragraphs.first).alignment, 'left');
    e.run((WoHistory h, WoViewSelection s) => woToggleList(h, s, WoListKind.number));
    expect(woListKindOfSelection(e.document, e.view), WoListKind.number);
    // one list for all the cells
    expect(<int>{for (final int r in <int>[0, 1]) e.document.formats.listOf(e.cell(r, 1).paragraphs.first)!.numId}, hasLength(1));
    e.run((WoHistory h, WoViewSelection s) => woSetParagraphStyle(h, s, 'Heading 1'));
    expect(woParagraphStyleOf(e.document, e.view)!.toLowerCase(), 'heading 1');
    for (int i = 0; i < 4; i++) {
      e.history.undo();
    }
    expect(bold(0, 1), isFalse);
  });

  test('empty cells made bold: what is typed there later is bold', () {
    final Editor e = Editor();
    e.run((WoHistory h, WoViewSelection s) => woInsertTable(h, s, rows: 1, columns: 2));
    e.select(0, 0, 0, 1);
    e.run((WoHistory h, WoViewSelection s) => woFormatText(h, s, const WoCharacterFormat(bold: true)));
    e.selection = (anchor: e.selection.caret, caret: e.selection.caret);
    e.type('x');
    final WoParagraph p = e.cell(0, 1).paragraphs.first;
    expect(e.document.formats.runFormat(p, p.runs.first).bold, isTrue);
  });

  test('selecting rows and columns, cell formatting keeps the selection', () {
    final Editor e = filled();
    e.select(1, 1, 1, 1);
    WoCellRange select(WoTablePart part) {
      e.selection = woSelectInTable(e.document, e.view, part)!;
      return woCellsOf(e.document, e.view)!;
    }

    expect(select(WoTablePart.row).cells, hasLength(3));
    e.run((WoHistory h, WoViewSelection s) => woFormatCells(h, s, const WoCellSettings(shading: 'DEEAF6')));
    expect(woCellsOf(e.document, e.view)!.cells, hasLength(3));
    expect(e.cell(1, 2).shading, 'DEEAF6');
    expect(select(WoTablePart.table).cells, hasLength(6));
    e.select(0, 2, 0, 2);
    final WoCellRange column = select(WoTablePart.column);
    expect(column.cells, hasLength(2));
    e.run((WoHistory h, WoViewSelection s) => woEditTable(h, s, WoTableAction.deleteColumns));
    expect(e.text, 'a|b\nd|e');
    // the widths of a table that the caret is not in
    final WoParagraph after = e.document.body.paragraphs.last;
    e.selection = (anchor: (paragraph: after, offset: 0), caret: (paragraph: after, offset: 0));
    e.run((WoHistory h, WoViewSelection s) =>
        woSetColumnWidths(h, s, (paragraph: e.cell(0, 0).paragraphs.first, offset: 0), const <int>[1000, 2000]));
    expect(e.table.gridColumns, <int>[1000, 2000]);
    expect(e.selection.caret.paragraph, after);
  });

  test('the style of the table, its options and the repeated header row', () {
    final Editor e = filled();
    e.select(1, 0, 1, 1);
    e.run((WoHistory h, WoViewSelection s) => woFormatTable(h, s, style: 'Grid Table 5 Dark Accent 2'));
    e.run((WoHistory h, WoViewSelection s) => woFormatTable(h, s, look: e.table.look.copyWith(lastRow: true)));
    e.run((WoHistory h, WoViewSelection s) => woFormatTable(h, s, repeatHeader: true));
    expect(e.table.styleName, 'Grid Table 5 Dark Accent 2');
    expect((e.table.look.firstRow, e.table.look.lastRow), (true, true));
    expect(e.table.headerRows, 1);
    // the same cells are selected
    expect((e.selection.anchor.paragraph, e.selection.caret.paragraph),
        (e.cell(1, 0).paragraphs.first, e.cell(1, 1).paragraphs.first));
    expect(e.text, 'a|b|c\nd|e|f');
    e.run((WoHistory h, WoViewSelection s) => woFormatTable(h, s, repeatHeader: false));
    expect(e.table.headerRows, 0);
    e.history.undo();
    e.history.undo();
    e.history.undo();
    expect((e.table.look.lastRow, e.table.headerRows), (false, 0));
    e.history.undo();
    expect(e.table.styleName, 'Table Grid');
  });

  test('cut and paste of text with a table in it', () {
    final Editor e = Editor();
    e.type('start');
    e.run((WoHistory h, WoViewSelection s) => woInsertTable(h, s, rows: 1, columns: 2));
    e.type('cell');
    e.selection = (anchor: (paragraph: e.document.body.paragraphs.last, offset: 0), caret: (paragraph: e.document.body.paragraphs.last, offset: 0));
    e.type('end');
    e.selection = (
      anchor: (paragraph: e.document.body.paragraphs.first, offset: 2),
      caret: (paragraph: e.document.body.paragraphs.last, offset: 1),
    );
    List<String> texts() => e.document.body.paragraphs.map((WoParagraph p) => p.text).toList();
    final WoFragment fragment = woSelectedFragment(e.document, e.view)!;
    e.run(woDeleteBackward);
    expect(texts(), <String>['stnd']);
    e.run((WoHistory h, WoViewSelection s) => woPasteFragment(h, s, fragment));
    expect(texts(), <String>['start', 'cell', '', 'end']);
    expect(e.text, 'cell|');
  });
}
