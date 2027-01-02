// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands for tables of contents, between the document view and the
// model.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'text_edits.dart';

/// Inserts a table of contents at the caret, or in the place of the one the
/// caret is in, see [woInsertTableOfContents]: with the headings down to
/// [levels], with a title above it if [title]. [layout] is the layout of the
/// view.
WoTextSelection woInsertToc(WoHistory history, WoTextSelection selection,
    {int levels = 3,
    bool title = true,
    bool pageNumbers = true,
    bool links = true,
    WoLayoutJob? layout,
    WoHyphenation? hyphenation}) {
  final WoTextPoint at = selection.caret;
  final WoTextPoint caret = woInsertTableOfContents(history, at.paragraph, at.offset,
          label: woTrMark('Table of contents'),
          instruction: WoTocOptions.instruction(levels: levels, pageNumbers: pageNumbers, links: links),
          title: title ? woTr('Contents') : null,
          emptyText: woTr('No table of contents entries found.'),
          replaced: history.document.tableOfContentsAt(at.paragraph),
          layout: layout,
          hyphenation: hyphenation,
          selection: selection)
      .caret;
  return (anchor: caret, caret: caret);
}

/// Updates the table of contents of the caret, or all of the document if the
/// caret is in none: the entries, or only the page numbers ([numbersOnly]).
/// Returns the selection after it, null if nothing had to be changed.
WoTextSelection? woUpdateToc(WoHistory history, WoTextSelection selection,
    {bool numbersOnly = false, WoLayoutJob? layout, WoHyphenation? hyphenation}) {
  final WoDocument document = history.document;
  final WoTableOfContents? here = document.tableOfContentsAt(selection.caret.paragraph);
  final WoTextPoint? caret = woUpdateTablesOfContents(history, here == null ? document.tablesOfContents : <WoTableOfContents>[here],
          label: numbersOnly ? woTrMark('Update page numbers') : woTrMark('Update table of contents'),
          numbersOnly: numbersOnly,
          emptyText: woTr('No table of contents entries found.'),
          layout: layout,
          hyphenation: hyphenation,
          selection: selection)
      ?.caret;
  if (caret == null) return null;
  // a selection outside of the tables stays
  return caret == selection.caret && document.tableOfContentsAt(selection.anchor.paragraph) == null
      ? selection
      : (anchor: caret, caret: caret);
}

/// Removes the table of contents of the caret, or the first one of the
/// document. Null if there is none.
WoTextSelection? woRemoveToc(WoHistory history, WoTextSelection selection) {
  final WoDocument document = history.document;
  final WoTableOfContents? table =
      document.tableOfContentsAt(selection.caret.paragraph) ?? document.tablesOfContents.firstOrNull;
  if (table == null) return null;
  final WoTextPoint caret = history
      .transact(woTrMark('Remove table of contents'),
          () => history.apply(WoRemoveTableOfContents(table, caret: selection.caret)),
          selection: selection)
      .caret;
  return (anchor: caret, caret: caret);
}

/// Add text: lists the selected paragraphs in tables of contents at [level]
/// (1 to 3) by giving them the style of a heading, or no longer (0). The
/// tables have to be updated then.
WoTextSelection? woSetTocLevel(WoHistory history, WoViewSelection selection, int level) =>
    woSetParagraphStyle(history, selection, level == 0 ? 'Normal' : 'Heading $level');
