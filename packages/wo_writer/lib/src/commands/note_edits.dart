// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Footnotes and endnotes: from the selection of the view to the edits of the
// model.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'text_edits.dart';

/// Inserts a footnote or endnote behind the selected text or at the caret.
/// Returns the place for its text. Throws a [WoDocxException] in a header, a
/// footer or a note; nothing is changed then.
WoTextSelection woInsertNote(WoHistory history, WoViewSelection selection, WoNoteKind kind) {
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint caret = history.transact(
      kind == WoNoteKind.footnote ? woTrMark('Insert footnote') : woTrMark('Insert endnote'),
      () => history.apply(WoInsertNote(end.paragraph, end.offset, kind)).caret,
      selection: woSelectionOf(selection));
  return (anchor: caret, caret: caret);
}
