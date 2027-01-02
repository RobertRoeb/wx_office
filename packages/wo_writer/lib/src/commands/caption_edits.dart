// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Captions: from the selection of the view to the edits of the model.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

import 'text_edits.dart';

/// What [woInsertCaption] gives a caption to: the object that is selected alone
/// or else the place of the caret, and whether it is a table or floats.
({WoTextPoint at, bool isTable, bool isFloating}) woCaptionPlace(WoDocument document, WoViewSelection selection) {
  final WoTextSelection now = woSelectionOf(selection);
  final WoTextPoint caret = now.caret;
  if (now.anchor.paragraph == caret.paragraph && (now.anchor.offset - caret.offset).abs() == 1) {
    final WoTextPoint start = now.anchor.offset < caret.offset ? now.anchor : caret;
    final WoObject? object = document.objectAt(start.paragraph, start.offset);
    if (object != null) return (at: start, isTable: false, isFloating: object.floating != null);
  }
  // (at the caret may be an object that is not meant: the end of the paragraph)
  return (
    at: (paragraph: caret.paragraph, offset: caret.paragraph.text.length),
    isTable: document.cellOf(caret.paragraph) != null,
    isFloating: false,
  );
}

/// Inserts a caption for the selected object, or else the table or paragraph of
/// the caret ([WoCaptionEdits.insertCaption]). Returns its end.
WoTextSelection woInsertCaption(WoHistory history, WoViewSelection selection,
    {required String label, String text = '', bool? above}) {
  final WoTextPoint at = woCaptionPlace(history.document, selection).at;
  final WoTextPoint end = history.transact(
      woTrMark('Insert caption'), () => history.insertCaption(at, label: label, text: text, above: above),
      selection: woSelectionOf(selection));
  return (anchor: end, caret: end);
}

/// Puts the numbers of the captions right ([WoCaptionEdits.updateCaptions]).
/// Returns null if they are.
WoTextSelection? woUpdateCaptions(WoHistory history, WoViewSelection selection) {
  if (history.document.captions.every((WoCaption c) => c.number == null || c.number == c.shown)) return null;
  final WoTextSelection now = woSelectionOf(selection);
  final WoTextPoint caret =
      history.transact(woTrMark('Update captions'), () => history.updateCaptions(now.caret), selection: now);
  return (anchor: caret, caret: caret);
}
