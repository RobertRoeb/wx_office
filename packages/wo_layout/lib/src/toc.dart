// Tables of contents with the page numbers of the laid out document.

import 'package:wo_docx/wo_docx.dart';

import 'page_layout.dart';
import 'paragraph_layout.dart';

/// Gives the page number of places in the body of a document laid out in
/// [pages], in the format of their section (`iv`), as a table of contents
/// shows it.
WoPageTextOf woPageTextOf(List<WoPage> pages) {
  // the page of every line, by the paragraph and where the line begins
  final Map<WoParagraph, List<(int, WoPage)>> lines = <WoParagraph, List<(int, WoPage)>>{};
  for (final WoPage page in pages) {
    for (final WoPlacedLine placed in page.lines) {
      if (placed.repeated) continue;
      // (a line without boxes is one that a page break leaves empty)
      final WoLayoutBox? first =
          placed.line.boxes.where((WoLayoutBox b) => b.kind != WoBoxKind.label).firstOrNull;
      final List<(int, WoPage)> of = lines.putIfAbsent(placed.paragraph, () => <(int, WoPage)>[]);
      if (first != null) {
        of.add((first.start, page));
      } else if (of.isEmpty) {
        of.add((0, page));
      }
    }
  }
  return (WoTextPoint heading) {
    final List<(int, WoPage)>? of = lines[heading.paragraph];
    if (of == null) return null;
    WoPage page = of.first.$2;
    for (final (int start, WoPage at) in of) {
      if (start <= heading.offset) page = at;
    }
    return woFormatNumber(page.pageNumber, page.section.pageNumberFormat);
  };
}

/// Inserts a table of contents at [offset] of [paragraph] (see
/// [WoInsertTableOfContents]) as one transaction of [history], with the
/// right page numbers; it takes the place of the table [replaced], if one is
/// given. The rest is as with [woUpdateTablesOfContents].
WoChange woInsertTableOfContents(WoHistory history, WoParagraph paragraph, int offset,
    {required String label,
    String? instruction,
    String? title,
    String emptyText = woNoTocEntries,
    WoTableOfContents? replaced,
    WoLayoutJob? layout,
    WoHyphenation? hyphenation,
    WoTextSelection? selection}) {
  final WoDocument document = history.document;
  WoTextPoint at = (paragraph: paragraph, offset: offset);
  return history.transact(label, () {
    if (replaced != null) at = history.apply(WoRemoveTableOfContents(replaced, caret: at)).caret;
    final WoChange change = history.apply(WoInsertTableOfContents(at.paragraph, at.offset,
        instruction: instruction ?? WoTocOptions.instruction(), title: title, emptyText: emptyText));
    final int index =
        document.tablesOfContents.indexWhere((WoTableOfContents t) => t.contains(change.caret.paragraph));
    return _settle(history, <int>[index], change, layout, hyphenation) ?? change;
  }, selection: selection ?? (anchor: at, caret: at));
}

/// Makes the entries of [tables] anew ([WoUpdateTableOfContents]), or only
/// sets their page numbers ([numbersOnly], and for a table whose options are
/// not supported), as one transaction of [history] named [label]. Returns the
/// last change, whose caret is where the caret goes; null if there was
/// nothing to change.
///
/// The pages are laid out for it: as a table may get longer or shorter, the
/// numbers are set again until they are those of the pages. [layout] is the
/// last layout of the document, in its present state, whose paragraphs are
/// used again; the document is laid out with [hyphenation].
///
/// ```dart
/// woUpdateTablesOfContents(history, document.tablesOfContents, label: 'Update');
/// ```
WoChange? woUpdateTablesOfContents(WoHistory history, List<WoTableOfContents> tables,
    {required String label,
    bool numbersOnly = false,
    String emptyText = woNoTocEntries,
    WoLayoutJob? layout,
    WoHyphenation? hyphenation,
    WoTextSelection? selection}) {
  final WoDocument document = history.document;
  final List<WoTableOfContents> all = document.tablesOfContents;
  final List<int> indexes = <int>[
    for (int i = 0; i < all.length; i++)
      if (tables.any((WoTableOfContents t) => t.paragraphs.first == all[i].paragraphs.first)) i,
  ];
  WoTextPoint? caret = selection?.caret;
  return history.transact(label, () {
    WoChange? last;
    if (!numbersOnly) {
      for (final int i in indexes) {
        final WoTableOfContents table = document.tablesOfContents[i];
        if (!table.options.isSupported) continue;
        last = history.apply(WoUpdateTableOfContents(table, emptyText: emptyText, caret: caret));
        if (caret != null) caret = last.caret;
      }
    }
    return _settle(history, indexes, last, layout, hyphenation, caret: caret) ?? last;
  }, selection: selection);
}

// Sets the page numbers of the tables of contents [indexes] until they are
// right; returns the last change, if there was one. (Where a number itself
// moves a heading to another page and back, the last one stays.)
WoChange? _settle(WoHistory history, List<int> indexes, WoChange? change, WoLayoutJob? layout, WoHyphenation? hyphenation,
    {WoTextPoint? caret}) {
  final WoDocument document = history.document;
  WoChange? last;
  WoTextPoint? at = caret ?? change?.caret;
  WoLayoutJob? job = layout;
  for (int round = 0; round < 5; round++) {
    job = WoLayoutJob(document, hyphenation: hyphenation, reuse: job, showRevisions: layout?.showRevisions ?? false);
    while (!job.step(1 << 30)) {}
    final WoPageTextOf pageText = woPageTextOf(job.pages);
    bool right = true;
    for (final int i in indexes) {
      final WoTableOfContents table = document.tablesOfContents[i];
      if (table.pageNumbers.every((WoTocPageNumber n) =>
          n.heading == null || (pageText(n.heading!) ?? n.text) == n.text)) {
        continue;
      }
      right = false;
      last = history.apply(WoUpdateTocPageNumbers(table, pageText, caret: at));
      if (at != null) at = last.caret;
    }
    if (right) break;
  }
  return last;
}
