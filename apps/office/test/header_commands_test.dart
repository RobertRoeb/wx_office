// The commands for headers and footers, from the page to the document. Needs
// the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/header_edits.dart';
import 'package:wo_writer/src/commands/table_edits.dart';
import 'package:wo_writer/src/commands/text_edits.dart';

class Editor {
  // Sections with these numbers of pages.
  Editor(List<int> sections) {
    WoTextPoint at = selection.caret;
    for (int i = 0; i < sections.length; i++) {
      at = history.apply(WoInsertText(at.paragraph, at.offset, 'S${i + 1}')).caret;
      for (int page = 1; page < sections[i]; page++) {
        at = history.apply(WoInsertBreak.page(at.paragraph, at.offset)).caret;
        at = history.apply(WoInsertText(at.paragraph, at.offset, 'S${i + 1}')).caret;
      }
      if (i + 1 < sections.length) at = history.apply(WoInsertBreak.section(at.paragraph, at.offset)).caret;
    }
    selection = (anchor: at, caret: at);
  }

  final WoDocument document = WoDocument.blank();
  late final WoHistory history = WoHistory(document);
  late WoTextSelection selection =
      (anchor: (paragraph: document.paragraphs.first, offset: 0), caret: (paragraph: document.paragraphs.first, offset: 0));

  List<WoPage> get pages => woLayoutDocument(document).pages;

  WoHeaderPlace place(int page, {bool footer = false, bool? titlePage, bool? evenPages}) =>
      woHeaderPlaceOf(document, pages, page, footer: footer, titlePage: titlePage, evenPages: evenPages);

  void run(WoTextSelection? Function(WoHistory history, WoTextSelection selection) edit) =>
      selection = edit(history, selection) ?? selection;

  // Begins to edit the header or footer of [page] and types [text].
  void type(int page, String text, {bool footer = false}) {
    run((WoHistory h, WoTextSelection s) => woEditHeaderFooter(h, place(page, footer: footer), s.caret));
    inStory(page, (WoHistory h, WoViewSelection s) => woInsertText(h, s, text));
  }

  // A command for the selection in the header or footer of [page].
  void inStory(int page, WoTextSelection? Function(WoHistory history, WoViewSelection selection) edit) {
    final List<WoPage> all = pages;
    final String part = document.partOf(selection.caret.paragraph);
    final WoPlacedContent story =
        <WoPlacedContent>[?all[page].header, ?all[page].footer].firstWhere((WoPlacedContent c) => c.part == part);
    selection = edit(history, (
          map: WoTextMap.story(all, page, story),
          anchor: WoTextPosition(selection.anchor.paragraph, selection.anchor.offset),
          caret: WoTextPosition(selection.caret.paragraph, selection.caret.offset),
        )) ??
        selection;
  }

  // The text of the header and the footer of every page.
  List<String> get shown {
    String text(WoPlacedContent? content) => content == null
        ? '-'
        : <String>[
            for (final WoPlacedLine l in content.lines) l.line.boxes.map((WoLayoutBox b) => b.kind == WoBoxKind.space ? ' ' : b.text).join(),
          ].join('/');
    return <String>[for (final WoPage p in pages) '${text(p.header)}|${text(p.footer)}'];
  }

  int get offset => selection.caret.offset;
}

void main() {
  test('a header for all pages', () {
    final Editor e = Editor(<int>[2, 1]);
    final WoTextSelection before = e.selection;
    e.type(2, 'Title');
    // in the first section, for those after it too
    expect(e.shown, <String>['Title|-', 'Title|-', 'Title|-']);
    expect(e.document.sections.first.properties.headerParts, hasLength(1));
    expect(e.document.sections.last.properties.headerParts, isEmpty);
    expect(e.offset, 5);
    // an existing one: no change
    final int version = e.history.version;
    e.run((WoHistory h, WoTextSelection s) => woEditHeaderFooter(h, e.place(1), s.caret));
    expect(e.history.version, version);
    expect(e.offset, 0);
    e.history.undo();
    expect(e.history.undo(), before);
    expect(e.shown, <String>['-|-', '-|-', '-|-']);
  });

  test('page numbers', () {
    final Editor e = Editor(<int>[3])..type(0, 'Report', footer: true);
    e.run((WoHistory h, WoTextSelection s) => woInsertPageNumber(h, e.place(0, footer: true), 'center', s));
    expect(e.shown, <String>['-|1/Report', '-|2/Report', '-|3/Report']);
    expect(e.offset, 1);
    expect(e.document.formats.paragraphFormat(e.selection.caret.paragraph).alignment, 'center');
    // aligned anew, not a second one
    e.run((WoHistory h, WoTextSelection s) => woInsertPageNumber(h, e.place(1, footer: true), 'right', s));
    expect(e.shown.last, '-|3/Report');
    expect(e.document.formats.paragraphFormat(e.selection.caret.paragraph).alignment, 'right');
    // "1 of 3" at the caret
    e.inStory(0, (WoHistory h, WoViewSelection s) => woInsertText(h, s, ' of '));
    e.inStory(0, (WoHistory h, WoViewSelection s) => woInsertField(h, s, 'NUMPAGES'));
    expect(e.shown.last, '-|3 of 3/Report');
    // Backspace takes the whole field
    e.inStory(0, woDeleteBackward);
    expect(e.shown.last, '-|3 of /Report');
    expect(e.offset, 5);
    e.run((WoHistory h, WoTextSelection s) => woInsertPageNumber(h, e.place(0), 'left', s));
    expect(e.shown.last, '3|3 of /Report');
  });

  test('replacing selected text by a field', () {
    final Editor e = Editor(<int>[2])..type(0, 'abcd');
    final WoParagraph p = e.selection.caret.paragraph;
    e.selection = (anchor: (paragraph: p, offset: 3), caret: (paragraph: p, offset: 1));
    e.inStory(0, (WoHistory h, WoViewSelection s) => woInsertField(h, s, 'PAGE'));
    expect(e.shown, <String>['a1d|-', 'a2d|-']);
    e.history.undo();
    expect(e.shown, <String>['abcd|-', 'abcd|-']);
  });

  test('a different first page, odd and even pages', () {
    final Editor e = Editor(<int>[4])..type(0, 'All');
    e.run((WoHistory h, WoTextSelection s) => woSetTitlePage(h, e.place(0, titlePage: true), s, value: true));
    expect(e.shown, <String>['|-', 'All|-', 'All|-', 'All|-']);
    // the caret is in the new one
    e.inStory(0, (WoHistory h, WoViewSelection s) => woInsertText(h, s, 'First'));
    e.run((WoHistory h, WoTextSelection s) => woEditHeaderFooter(h, e.place(1), s.caret));
    e.run((WoHistory h, WoTextSelection s) => woSetEvenPages(h, e.place(1, evenPages: true), s, value: true));
    e.inStory(1, (WoHistory h, WoViewSelection s) => woInsertText(h, s, 'Even'));
    expect(e.shown, <String>['First|-', 'Even|-', 'All|-', 'Even|-']);
    // off again: the caret goes to the one shown instead
    e.run((WoHistory h, WoTextSelection s) => woSetEvenPages(h, e.place(1, evenPages: false), s, value: false));
    expect(e.shown, <String>['First|-', 'All|-', 'All|-', 'All|-']);
    expect(e.selection.caret.paragraph.text, 'All');
    // on a page where nothing changes it stays
    e.selection = (anchor: (paragraph: e.selection.caret.paragraph, offset: 2), caret: (paragraph: e.selection.caret.paragraph, offset: 2));
    e.run((WoHistory h, WoTextSelection s) => woSetTitlePage(h, e.place(2, titlePage: false), s, value: false));
    expect(e.shown.first, 'All|-');
    expect(e.offset, 2);
  });

  test('sections of their own', () {
    final Editor e = Editor(<int>[1, 1, 1])..type(0, 'A');
    expect(<bool>[for (int i = 0; i < 3; i++) woIsLinkedToPrevious(e.document, e.place(i))], <bool>[false, true, true]);
    e.run((WoHistory h, WoTextSelection s) => woLinkToPrevious(h, e.place(1), s, value: false));
    e.inStory(1, (WoHistory h, WoViewSelection s) => woInsertText(h, s, 'B'));
    expect(e.shown, <String>['A|-', 'BA|-', 'BA|-']);
    e.run((WoHistory h, WoTextSelection s) => woLinkToPrevious(h, e.place(1), s, value: true));
    expect(e.shown, <String>['A|-', 'A|-', 'A|-']);
    expect(e.selection.caret.paragraph.text, 'A');
    e.history.undo();
    expect(e.shown, <String>['A|-', 'BA|-', 'BA|-']);
    // the first section has none before
    expect(woLinkToPrevious(e.history, e.place(0), e.selection, value: true), isNull);
  });

  test('removing', () {
    final Editor e = Editor(<int>[2])..type(0, 'x', footer: true);
    expect(woRemoveHeaderFooter(e.history, e.place(0), e.selection), isNull);
    e.run((WoHistory h, WoTextSelection s) => woRemoveHeaderFooter(h, e.place(1, footer: true), s));
    expect(e.shown, <String>['-|', '-|']);
    expect(e.offset, 0);
    e.history.undo();
    expect(e.shown, <String>['-|x', '-|x']);
  });

  test('editing commands in a header', () {
    final Editor e = Editor(<int>[1, 1])..type(0, 'one two');
    e.inStory(0, woNewParagraph);
    e.inStory(0, (WoHistory h, WoViewSelection s) => woInsertTable(h, s, rows: 1, columns: 2));
    e.inStory(0, (WoHistory h, WoViewSelection s) => woInsertText(h, s, 'cell'));
    expect(e.shown.first, startsWith('one two/cell/'));
    final WoHeaderFooter header = e.document.headerFooter(e.document.partOf(e.selection.caret.paragraph))!;
    final WoParagraph first = header.paragraphs.first;
    e.selection = (anchor: (paragraph: first, offset: 0), caret: (paragraph: first, offset: 3));
    e.inStory(0, (WoHistory h, WoViewSelection s) => woFormatText(h, s, const WoCharacterFormat(bold: true)));
    e.inStory(1, (WoHistory h, WoViewSelection s) {
      expect(woFormatOf(e.document, s).bold, isTrue);
      expect(woParagraphStyleOf(e.document, s), 'header');
      expect(() => woInsertBreak(h, s, WoBreakKind.column), throwsA(isA<WoDocxException>()));
      // the page setup is that of the section of the page
      return woSetPageSetup(h, s, const WoPageSetup(headerDistance: 300));
    });
    expect(<int?>[for (final WoSection s in e.document.sections) s.properties.headerDistance], <int>[708, 300]);
    // it can be read again
    final WoDocument read = WoDocument.read(e.document.save());
    expect(read.headerFooter(read.sections.first.properties.headerParts['default']!)!.paragraphs.first.text, 'one two');
  });
}
