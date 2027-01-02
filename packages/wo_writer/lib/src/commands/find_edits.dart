// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands for finding and replacing, between the document view and the
// model.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

/// What a search has found in a text (the body, or a header or footer), in
/// reading order, and the way from one match to the next.
class WoSearchResult {
  /// Searches [paragraphs] of [document].
  WoSearchResult(WoDocument document, this.search, Iterable<WoParagraph> paragraphs) {
    int index = 0;
    for (final WoParagraph paragraph in paragraphs) {
      _order[paragraph] = index++;
    }
    matches = document.find(search, paragraphs: _order.keys);
    for (final WoTextMatch match in matches) {
      (byParagraph[match.paragraph] ??= <({int start, int end})>[]).add((start: match.start, end: match.end));
    }
  }

  /// The search.
  final WoSearch search;

  /// The matches.
  late final List<WoTextMatch> matches;

  /// The matches of each paragraph that has some.
  final Map<WoParagraph, List<({int start, int end})>> byParagraph = <WoParagraph, List<({int start, int end})>>{};

  final Map<WoParagraph, int> _order = <WoParagraph, int>{};

  int _compare(WoTextPoint a, WoTextPoint b) {
    final int by = (_order[a.paragraph] ?? -1).compareTo(_order[b.paragraph] ?? -1);
    return by != 0 ? by : a.offset.compareTo(b.offset);
  }

  static WoTextPoint _startOf(WoTextMatch match) => (paragraph: match.paragraph, offset: match.start);
  static WoTextPoint _endOf(WoTextMatch match) => (paragraph: match.paragraph, offset: match.end);

  /// The match [index] as a selection.
  WoTextSelection selectionOf(int index) => (anchor: _startOf(matches[index]), caret: _endOf(matches[index]));

  (WoTextPoint, WoTextPoint) _sorted(WoTextSelection s) =>
      _compare(s.anchor, s.caret) <= 0 ? (s.anchor, s.caret) : (s.caret, s.anchor);

  /// The index of the match that is selected, -1 if none is.
  int indexOf(WoTextSelection selection) {
    final (WoTextPoint start, WoTextPoint end) = _sorted(selection);
    final int index = _firstFrom(start);
    return index < matches.length && _startOf(matches[index]) == start && _endOf(matches[index]) == end ? index : -1;
  }

  // The index of the first match that begins at [point] or after it (the
  // number of matches if there is none).
  int _firstFrom(WoTextPoint point) {
    int low = 0;
    int high = matches.length;
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      if (_compare(_startOf(matches[middle]), point) < 0) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// The match after [selection], or before it with [back]; from the end of
  /// the text it goes on at the start. With [including] a match that begins
  /// where the selection does counts too (while the text to look for is
  /// typed). -1 if nothing was found.
  int next(WoTextSelection selection, {bool back = false, bool including = false}) {
    if (matches.isEmpty) return -1;
    final (WoTextPoint start, WoTextPoint end) = _sorted(selection);
    if (back) {
      // the last one that begins before the selection
      final int index = _firstFrom(start) - 1;
      return index < 0 ? matches.length - 1 : index;
    }
    final int index = _firstFrom(including ? start : end);
    return index == matches.length ? 0 : index;
  }
}

/// Replaces the match with the [index] in [result] by [replacement]. Returns
/// the place behind the new text.
WoTextSelection woReplaceMatch(
    WoHistory history, WoTextSelection selection, WoSearchResult result, int index, String replacement) {
  final WoTextPoint caret = history.transact(
      woTrMark('Replace'), () => history.replaceMatch(result.search, result.matches[index], replacement),
      selection: selection);
  return (anchor: caret, caret: caret);
}

/// Replaces all matches of [result] by [replacement], in one undo step.
/// Returns the selection after it (the caret stays in its paragraph), null
/// if there was nothing to replace.
WoTextSelection? woReplaceAll(
    WoHistory history, WoTextSelection selection, WoSearchResult result, String replacement) {
  if (result.matches.isEmpty) return null;
  final WoTextPoint caret = history.transact(woTrMark('Replace all'), () {
    WoTextPoint caret = selection.caret;
    // from the end, so that the places before stay
    WoParagraph? before;
    WoParagraph? now;
    for (final WoTextMatch match in result.matches.reversed) {
      final WoParagraph paragraph = match.paragraph == before ? now! : match.paragraph;
      final WoTextPoint after = history.replaceMatch(
          result.search, (paragraph: paragraph, start: match.start, end: match.end), replacement);
      if (match.paragraph == selection.caret.paragraph) {
        // behind a match the caret moves with the text, inside behind it
        final int by = after.offset - match.end;
        final int offset = caret.offset >= match.end
            ? caret.offset + by
            : caret.offset > match.start
                ? after.offset
                : caret.offset;
        caret = (paragraph: after.paragraph, offset: offset);
      }
      before = match.paragraph;
      now = after.paragraph;
    }
    // (the caret was in a text box, whose shape is in a paragraph with another match)
    return history.document.hasParagraph(caret.paragraph) || now == null ? caret : (paragraph: now, offset: 0);
  }, selection: selection);
  return (anchor: caret, caret: caret);
}
