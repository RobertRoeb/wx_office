// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The text edits of the editing commands: from the selection of the view to
// transactions in the undo history of the document.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

/// The selection of the document view and the text map it is in, which
/// knows the characters and paragraphs (see `WxDocumentView.selection`).
typedef WoViewSelection = ({WoTextMap map, WoTextPosition anchor, WoTextPosition caret});

WoTextPoint _point(WoTextPosition position) => (paragraph: position.paragraph, offset: position.offset);

/// [selection] as points of the model.
WoTextSelection woSelectionOf(WoViewSelection selection) =>
    (anchor: _point(selection.anchor), caret: _point(selection.caret));

WoTextSelection _collapsed(WoTextPoint point) => (anchor: point, caret: point);

/// The table cells that [selection] selects as a block: where its two ends
/// are in different cells of a table, null otherwise. The editing commands
/// then change these cells, not the text from one end to the other.
WoCellRange? woSelectedCells(WoDocument document, WoViewSelection selection) {
  if (selection.anchor.paragraph == selection.caret.paragraph) return null;
  final WoCellRange? range = document.cellRange(selection.anchor.paragraph, selection.caret.paragraph);
  return range == null || range.isSingleCell ? null : range;
}

// Deletes the selected text from [start] to [end] (of selected cells what
// is in them), in the open transaction. Returns the place of the caret.
WoTextPoint _deleteSelected(WoHistory history, WoViewSelection selection, WoTextPosition start, WoTextPosition end) {
  if (start == end) return _point(start);
  if (woSelectedCells(history.document, selection) != null) {
    return history.apply(WoEditTable(_point(start), _point(end), WoTableAction.clearCells)).caret;
  }
  return history.apply(WoDeleteText(_point(start), _point(end))).caret;
}

// Applies an edit of whole paragraphs or their text to each of [cells], as
// one step named [label]. [edit] gets the first and the last place in a
// cell and the last paragraph changed before. Returns the same selection.
WoTextSelection _overCells(WoHistory history, WoViewSelection selection, WoCellRange cells, String label,
    WoEdit Function(WoTextPoint start, WoTextPoint end, WoParagraph? before) edit) {
  final Map<WoParagraph, WoParagraph> moved = <WoParagraph, WoParagraph>{};
  history.transact(label, () {
    WoParagraph? before;
    for (final WoTableCell cell in cells.cells) {
      final List<WoParagraph> paragraphs = cell.blocks.whereType<WoParagraph>().toList();
      if (paragraphs.isEmpty) continue;
      final List<WoParagraph> after = history.apply(edit((paragraph: paragraphs.first, offset: 0),
          (paragraph: paragraphs.last, offset: paragraphs.last.text.length), before)).paragraphs;
      for (int i = 0; i < paragraphs.length && i < after.length; i++) {
        moved[paragraphs[i]] = after[i];
      }
      if (after.isNotEmpty) before = after.last;
    }
  }, selection: woSelectionOf(selection));
  WoTextPoint now(WoTextPosition p) => (paragraph: moved[p.paragraph] ?? p.paragraph, offset: p.offset);
  return (anchor: now(selection.anchor), caret: now(selection.caret));
}

/// Backspace: deletes the selection, or the character before the caret (at
/// the start of a paragraph: joins it to the paragraph before). Returns the
/// selection after it, null if nothing was deleted. Throws a
/// [WoDocxException] where the model cannot delete yet (across a table
/// cell); nothing is changed then.
WoTextSelection? woDeleteBackward(WoHistory history, WoViewSelection selection) =>
    _delete(history, selection, woTrMark('Delete'), 'delete_backward', selection.map.previousCharacter);

/// Delete: deletes the selection, or the character after the caret (at the
/// end of a paragraph: joins the next one to it). See [woDeleteBackward].
WoTextSelection? woDeleteForward(WoHistory history, WoViewSelection selection) =>
    _delete(history, selection, woTrMark('Delete'), 'delete_forward', selection.map.nextCharacter);

/// Option+Backspace (macOS), Ctrl+Backspace: deletes the selection, or
/// back to the start of the word (as the caret moves with Option/Ctrl+Left).
/// See [woDeleteBackward].
WoTextSelection? woDeleteWordBackward(WoHistory history, WoViewSelection selection) =>
    _delete(history, selection, woTrMark('Delete'), 'delete_backward', selection.map.previousWordStart);

/// Option+Delete (macOS), Ctrl+Delete: deletes the selection, or to the end
/// of the word ([toWordEnd], macOS) or the start of the next word (Windows,
/// Linux), as the caret moves with Option/Ctrl+Right. See [woDeleteBackward].
WoTextSelection? woDeleteWordForward(WoHistory history, WoViewSelection selection, {required bool toWordEnd}) =>
    _delete(history, selection, woTrMark('Delete'), 'delete_forward',
        toWordEnd ? selection.map.nextWordEnd : selection.map.nextWordStart);

/// Typing: replaces the selection by [text] (one or more characters; `\t`
/// a tab, `\n` a line break, `\f` a page break). The text gets the
/// formatting of the character before it, and then [format] if given (what
/// was chosen in the ribbon with no text selected). Characters typed one
/// after another where the caret was left undo together. Returns the
/// selection after it (the caret behind the text). See [woDeleteBackward]
/// for the exception; text that cannot be run text throws too.
WoTextSelection woInsertText(WoHistory history, WoViewSelection selection, String text, {WoCharacterFormat? format}) {
  final WoTextMap map = selection.map;
  final WoTextPosition anchor = selection.anchor;
  final WoTextPosition caret = selection.caret;
  final bool forward = map.compare(anchor, caret) <= 0;
  final WoTextPosition start = forward ? anchor : caret;
  final WoTextPosition end = forward ? caret : anchor;
  final WoTextPoint after = history.transact(woTrMark('Typing'), () {
    final WoTextPoint at = _deleteSelected(history, selection, start, end);
    if (text.isEmpty) return at;
    final WoTextPoint typed = history.apply(WoInsertText(at.paragraph, at.offset, text, replaces: start != end)).caret;
    if (format == null || format.isEmpty) return typed;
    final WoChange formatted =
        history.apply(WoFormatText((paragraph: typed.paragraph, offset: at.offset), typed, format));
    return (paragraph: formatted.paragraphs.single, offset: typed.offset);
  },
      selection: woSelectionOf(selection),
      // a page break is a step of its own, as in Word
      mergeKey: text.contains('\f') ? null : 'typing');
  return _collapsed(after);
}

/// Deletes the selected text, if any, in the open transaction of [history];
/// returns the place where it was, or the caret.
WoTextPoint woDeleteSelected(WoHistory history, WoViewSelection selection) {
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  return _deleteSelected(history, selection, forward ? selection.anchor : selection.caret,
      forward ? selection.caret : selection.anchor);
}

WoTextSelection? _delete(WoHistory history, WoViewSelection selection, String label, String key,
    WoTextPosition Function(WoTextPosition) step) {
  final WoTextMap map = selection.map;
  WoTextPosition from = selection.anchor;
  final WoTextPosition to = selection.caret;
  final bool selected = from != to;
  if (!selected) {
    from = step(to);
    if (from == to) return null;
  }
  final bool forward = map.compare(from, to) <= 0;
  final WoTextPosition start = forward ? from : to;
  final WoTextPosition end = forward ? to : from;
  // at the start or end of a table cell, and beside a table, a character
  // is not deleted: that would join two cells (as in Word)
  if (!selected && !_sameContainer(history.document, start.paragraph, end.paragraph)) return null;
  // the end of a paragraph that is marked as deleted already: on to the other
  // side of it
  final bool acrossEnd = !selected && start.paragraph != end.paragraph;
  if (acrossEnd &&
      history.document.isTracking &&
      start.paragraph.trackedMark.deletion != null &&
      start.offset == start.paragraph.text.length &&
      end.offset == 0) {
    return _collapsed(_point(from));
  }
  final WoTextPoint after = history.transact(label, () {
    if (selected) return _deleteSelected(history, selection, start, end);
    final WoChange change = history.apply(WoDeleteText(_point(start), _point(end)));
    // (only marked as deleted: Delete goes over it)
    if (acrossEnd && !forward && change.paragraphs.length > 1) return (paragraph: change.paragraphs.last, offset: 0);
    return change.caret;
  },
      selection: woSelectionOf(selection),
      // characters deleted one after another undo together, as in Word
      mergeKey: selected ? null : key);
  return _collapsed(after);
}

// Whether [a] and [b] can be joined: both outside of tables or in the same
// cell, with no table between them.
bool _sameContainer(WoDocument document, WoParagraph a, WoParagraph b) {
  if (a == b) return true;
  final WoCellRange? cellA = document.cellRange(a);
  final WoCellRange? cellB = document.cellRange(b);
  if (cellA == null || cellB == null) return cellA == null && cellB == null;
  return cellA.isSame(cellB);
}

/// The selected text as plain text for the clipboard: paragraphs and line
/// breaks end with `\n`, tabs stay; drawings and other objects, page
/// breaks and soft hyphens are left out, a non-breaking hyphen becomes
/// `-`. Between selected table cells there are tabs, after a row `\n`.
/// Empty for an empty selection.
String woSelectedText(WoViewSelection selection) {
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  if (start == end) return '';
  final WoCellRange? cells = woSelectedCells(start.paragraph.document, selection);
  if (cells != null) {
    return cells.cellRows
        .map((List<WoTableCell?> row) => row
            .map((WoTableCell? cell) =>
                cell?.paragraphs.map((WoParagraph p) => _plainText(p.text)).join('\n') ?? '')
            .join('\t'))
        .join('\n');
  }
  final int first = map.indexOf(start.paragraph);
  final int last = map.indexOf(end.paragraph);
  if (first < 0 || last < 0) return '';
  final StringBuffer out = StringBuffer();
  for (int i = first; i <= last; i++) {
    final String text = map.paragraphs[i].text;
    final int from = i == first ? start.offset : 0;
    final int to = i == last ? end.offset : text.length;
    out.write(_plainText(text.substring(from.clamp(0, text.length), to.clamp(from, text.length))));
    if (i < last) out.write('\n');
  }
  return out.toString();
}

String _plainText(String text) {
  final StringBuffer out = StringBuffer();
  for (final int c in text.runes) {
    switch (c) {
      case 0x0C || 0x0E || 0x00AD || 0xFFFC:
        break;
      case 0x2011:
        out.write('-');
      default:
        out.writeCharCode(c);
    }
  }
  return out.toString();
}

/// The formatted text of [selection] (see `WoFragment`), null if nothing
/// is selected or the selection cannot be copied so (its ends are not in
/// the same container, as from the body into a table).
WoFragment? woSelectedFragment(WoDocument document, WoViewSelection selection) {
  if (selection.anchor == selection.caret) return null;
  try {
    return document.copyFragment(_point(selection.anchor), _point(selection.caret));
  } on WoDocxException {
    return null;
  }
}

/// Paste of formatted text: replaces the selection by [fragment]. Returns
/// the selection after it (the caret behind the text). See
/// [woDeleteBackward] for the exception.
/// [label] is the name of the undo step.
WoTextSelection woPasteFragment(WoHistory history, WoViewSelection selection, WoFragment fragment, {String? label}) {
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint after = history.transact(label ?? woTrMark('Paste'), () {
    final WoTextPoint at = _deleteSelected(history, selection, start, end);
    return history.apply(WoInsertFragment(at.paragraph, at.offset, fragment)).caret;
  }, selection: woSelectionOf(selection));
  return _collapsed(after);
}

/// Drag and drop of text: moves the formatted text of [selection] to [to]
/// (copies it with [copy]), in one undo step. Returns the selection after
/// it, the text at its new place (as Word), null where [to] is inside the
/// selection, or at its ends when moving (nothing to do).
///
/// Whole words of one paragraph take their space with them, as in Word
/// (`woSmartCut`, `woSmartInsertSpaces`): one space is left where they
/// were, and spaces are added where they go; these have the formatting of
/// the text there and are not selected.
///
/// Throws a [WoDocxException] where the model cannot copy or delete the
/// text (see [woDeleteBackward]).
WoTextSelection? woDropText(WoHistory history, WoViewSelection selection, WoTextPosition to, {required bool copy}) {
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  if (start == end || (map.compare(start, to) < 0 && map.compare(to, end) < 0)) return null;
  if (!copy && (to == start || to == end)) return null;
  final ({int cutStart, int cutEnd, int coreStart, int coreEnd})? smart =
      start.paragraph == end.paragraph ? woSmartCut(start.paragraph.text, start.offset, end.offset) : null;
  // the text to insert, and the text to delete when moving
  final WoTextPoint from = (paragraph: start.paragraph, offset: smart?.coreStart ?? start.offset);
  final WoTextPoint until = (paragraph: end.paragraph, offset: smart?.coreEnd ?? end.offset);
  final WoTextPoint cutStart = (paragraph: start.paragraph, offset: smart?.cutStart ?? start.offset);
  final WoTextPoint cutEnd = (paragraph: end.paragraph, offset: smart?.cutEnd ?? end.offset);
  final WoFragment fragment = history.document.copyFragment(from, until);
  final String? words = smart == null ? null : from.paragraph.text.substring(from.offset, until.offset);
  return history.transact(copy ? woTrMark('Copy text') : woTrMark('Move text'), () {
    WoTextPoint target = _point(to);
    if (!copy) {
      final WoChange deleted = history.apply(WoDeleteText(cutStart, cutEnd));
      // the paragraphs of the ends were merged into a new one: a target in
      // them moves into it
      final WoParagraph merged = deleted.caret.paragraph;
      final int at = map.indexOf(to.paragraph);
      if (at == map.indexOf(end.paragraph) && map.compare(end, to) <= 0) {
        // (a space after the end may have been deleted too)
        final int beyond = to.offset - cutEnd.offset;
        final int behind = beyond > 0 ? beyond : 0;
        // (not merged if the deletion is recorded)
        target = deleted.paragraphs.length > 1
            ? (paragraph: deleted.paragraphs.last, offset: behind)
            : (paragraph: merged, offset: cutStart.offset + behind);
      } else if (at == map.indexOf(start.paragraph)) {
        target = (paragraph: merged, offset: to.offset < cutStart.offset ? to.offset : cutStart.offset);
      }
    }
    if (words != null) {
      final ({bool before, bool after}) spaces =
          woSmartInsertSpaces(target.paragraph.text, target.offset, words);
      if (spaces.before || spaces.after) {
        final String text = spaces.before && spaces.after ? '  ' : ' ';
        final WoTextPoint typed = history.apply(WoInsertText(target.paragraph, target.offset, text)).caret;
        target = (paragraph: typed.paragraph, offset: target.offset + (spaces.before ? 1 : 0));
      }
    }
    final WoChange inserted = history.apply(WoInsertFragment(target.paragraph, target.offset, fragment));
    final WoTextPoint first = (paragraph: inserted.paragraphs.first, offset: target.offset);
    return (anchor: first, caret: inserted.caret);
  }, selection: woSelectionOf(selection));
}

/// Paste of plain text: replaces the selection by [text], a paragraph for
/// each line (`\n`, `\r\n` or `\r` end one); tabs stay, other control
/// characters are left out. The text gets the formatting of the character
/// before it. Returns the selection after it (the caret behind the text),
/// null if there is nothing to paste. See [woDeleteBackward] for the
/// exception.
WoTextSelection? woPasteText(WoHistory history, WoViewSelection selection, String text) {
  final List<String> lines = _pastedLines(text);
  if (lines.length == 1 && lines.single.isEmpty) return null;
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint after = history.transact(woTrMark('Paste'), () {
    return _insertLines(history, _deleteSelected(history, selection, start, end), lines).caret;
  }, selection: woSelectionOf(selection));
  return _collapsed(after);
}

/// Drag and drop from another window or program: inserts [fragment], or
/// [text] without one, at [to], in one undo step. Returns the selection after
/// it, the text at its new place (as [woDropText], which it also follows with
/// the spaces around words); null if there is nothing to insert, or if [to]
/// is not in the document any more (it was edited since the drop).
WoTextSelection? woDropData(WoHistory history, WoViewSelection selection, WoTextPosition to,
    {WoFragment? fragment, String text = ''}) {
  if (!selection.map.contains(to.paragraph)) return null;
  final List<String> lines = _pastedLines(text);
  if (fragment == null && lines.length == 1 && lines.single.isEmpty) return null;
  final String words = fragment?.text ?? lines.join('\n');
  return history.transact(woTrMark('Insert text'), () {
    WoTextPoint at = _point(to);
    if (!words.contains('\n')) {
      final ({bool before, bool after}) spaces = woSmartInsertSpaces(at.paragraph.text, at.offset, words);
      if (spaces.before || spaces.after) {
        final WoTextPoint typed = history
            .apply(WoInsertText(at.paragraph, at.offset, spaces.before && spaces.after ? '  ' : ' '))
            .caret;
        at = (paragraph: typed.paragraph, offset: at.offset + (spaces.before ? 1 : 0));
      }
    }
    if (fragment != null) {
      final WoChange inserted = history.apply(WoInsertFragment(at.paragraph, at.offset, fragment));
      return (anchor: (paragraph: inserted.paragraphs.first, offset: at.offset), caret: inserted.caret);
    }
    return _insertLines(history, at, lines);
  }, selection: woSelectionOf(selection));
}

/// Image files dropped from another program: inserts [images] one after the
/// other into the line at [to], in one undo step. Returns the selection after
/// it, the pictures; null if there are none, or if [to] is not in the document
/// any more (it was edited since the drop).
WoTextSelection? woDropPictures(
    WoHistory history, WoViewSelection selection, WoTextPosition to, List<WoImageData> images) {
  if (images.isEmpty || !selection.map.contains(to.paragraph)) return null;
  return history.transact(woTrMark('Insert picture'), () {
    WoTextPoint at = _point(to);
    for (final WoImageData image in images) {
      at = history.apply(WoInsertFragment(at.paragraph, at.offset, WoFragment.picture(image))).caret;
    }
    // (a picture goes into the paragraph, which stays one)
    return (anchor: (paragraph: at.paragraph, offset: to.offset), caret: at);
  }, selection: woSelectionOf(selection));
}

// The lines of [text] from another program, without control characters.
List<String> _pastedLines(String text) => <String>[
      for (final String line in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n'))
        String.fromCharCodes(line.runes.where((int c) => c == 0x09 || (c >= 0x20 && c != 0x7F && c != 0xFFFC))),
    ];

// Inserts [lines] as paragraphs at [at]; returns the text inserted.
WoTextSelection _insertLines(WoHistory history, WoTextPoint at, List<String> lines) {
  final int start = at.offset;
  WoTextPoint point = at;
  WoTextPoint? first;
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].isNotEmpty) {
      point = history.apply(WoInsertText(point.paragraph, point.offset, lines[i])).caret;
      if (i == 0) first = (paragraph: point.paragraph, offset: start);
    }
    if (i < lines.length - 1) {
      final WoChange split = history.apply(WoSplitParagraph(point.paragraph, point.offset));
      if (i == 0) first = (paragraph: split.paragraphs.first, offset: start);
      point = split.caret;
    }
  }
  return (anchor: first ?? at, caret: point);
}

/// Enter: deletes the selection and splits the paragraph at the caret. At
/// the end of a paragraph whose style names another one to follow
/// (`w:next`, Heading 1 → Normal), the new paragraph gets that style, as in
/// Word. Returns the selection after it (the start of the new paragraph).
/// See [woDeleteBackward] for the exception.
WoTextSelection woNewParagraph(WoHistory history, WoViewSelection selection) {
  final WoTextMap map = selection.map;
  final WoTextPosition anchor = selection.anchor;
  final WoTextPosition caret = selection.caret;
  final bool forward = map.compare(anchor, caret) <= 0;
  final WoTextPosition start = forward ? anchor : caret;
  final WoTextPosition end = forward ? caret : anchor;
  final WoChange change = history.transact(woTrMark('New paragraph'), () {
    final WoTextPoint at = _deleteSelected(history, selection, start, end);
    final String? next = at.offset == at.paragraph.text.length
        ? history.document.formats.nextParagraphStyleName(at.paragraph)
        : null;
    final WoChange split = history.apply(WoSplitParagraph(at.paragraph, at.offset));
    if (next == null) return split;
    return history.apply(WoSetParagraphStyle(split.caret, split.caret, next));
  }, selection: woSelectionOf(selection));
  return _collapsed(change.caret);
}

/// Character formatting from the ribbon: gives the selected text [format].
/// Returns the selection after it (the same text, selected), null for an
/// empty selection (nothing to format; the caller keeps the format for
/// the text typed next). See [woDeleteBackward] for the exception.
///
/// Nothing is done (no undo step) where the text has the values already.
WoTextSelection? woFormatText(WoHistory history, WoViewSelection selection, WoCharacterFormat format) {
  final WoTextMap map = selection.map;
  final WoTextPosition anchor = selection.anchor;
  final WoTextPosition caret = selection.caret;
  if (anchor == caret || format.isEmpty) return null;
  final WoCharacterFormat now = woFormatOf(history.document, selection);
  bool has<T>(T? wanted, T? current) => wanted == null || wanted == current;
  if (has(format.bold, now.bold) &&
      has(format.italic, now.italic) &&
      has(format.strike, now.strike) &&
      has(format.underline, now.underline) &&
      has(format.verticalAlign, now.verticalAlign) &&
      has(format.font, now.font) &&
      has(format.fontSize, now.fontSize) &&
      has(format.color?.toUpperCase(), now.color) &&
      has(format.highlight, now.highlight)) {
    return null;
  }
  final WoCellRange? cells = woSelectedCells(history.document, selection);
  if (cells != null) {
    return _overCells(history, selection, cells, woTrMark('Format'),
        (WoTextPoint a, WoTextPoint b, WoParagraph? _) => WoFormatText(a, b, format, withMark: true));
  }
  final bool forward = map.compare(anchor, caret) <= 0;
  final WoTextPosition start = forward ? anchor : caret;
  final WoTextPosition end = forward ? caret : anchor;
  final WoChange change = history.transact(woTrMark('Format'),
      () => history.apply(WoFormatText(_point(start), _point(end), format)),
      selection: woSelectionOf(selection));
  // the formatted paragraphs are new nodes: the selection moves to them
  final List<WoParagraph> paragraphs = change.paragraphs;
  final WoTextPoint first = (paragraph: paragraphs.first, offset: start.offset);
  final WoTextPoint last = (paragraph: paragraphs.last, offset: end.offset);
  return forward ? (anchor: first, caret: last) : (anchor: last, caret: first);
}

/// The character formatting of [selection] as the ribbon shows it, every
/// value given: `none`, `baseline`, `auto` where there is no underline,
/// super- or subscript, colour, highlight. A value is null where the
/// selected text is mixed. With nothing selected it is the formatting that
/// typed text gets: that of the character before the caret (at the start
/// of a paragraph of the first one; in an empty paragraph of the paragraph
/// mark).
WoCharacterFormat woFormatOf(WoDocument document, WoViewSelection selection) {
  final WoFormats formats = document.formats;
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  if (start == end) {
    final WoParagraph paragraph = start.paragraph;
    WoRun? before;
    WoRun? after;
    int position = 0;
    for (final WoRun run in paragraph.runs) {
      final int length = run.text.length;
      if (length > 0 && position < start.offset && start.offset <= position + length) before = run;
      if (length > 0 && after == null && position >= start.offset) after = run;
      position += length;
    }
    final WoRun? run = before ?? after;
    return _describe(run == null ? formats.paragraphMarkFormat(paragraph) : formats.runFormat(paragraph, run));
  }
  // the paragraphs of the selection in reading order
  final WoCellRange? cells = woSelectedCells(document, selection);
  final List<WoParagraph> all = _allParagraphs(document, selection.map, cells);
  final int first = cells != null ? 0 : all.indexOf(start.paragraph);
  final int last = cells != null ? all.length - 1 : all.indexOf(end.paragraph);
  if (first < 0 || last < first) return const WoCharacterFormat();
  WoCharacterFormat? result;
  int counted = 0;
  for (int i = first; i <= last; i++) {
    final WoParagraph paragraph = all[i];
    final int from = i == first && cells == null ? start.offset : 0;
    final int to = i == last && cells == null ? end.offset : 1 << 30;
    int position = 0;
    for (final WoRun run in paragraph.runs) {
      final int length = run.text.length;
      if (length > 0 && position < to && position + length > from) {
        // too large to look at all: mixed
        if (counted == _maxRuns) return const WoCharacterFormat();
        final WoCharacterFormat f = _describe(formats.runFormat(paragraph, run));
        result = result == null ? f : _common(result, f);
        counted++;
      }
      position += length;
    }
  }
  return result ?? const WoCharacterFormat();
}

// The paragraphs of [cells], or all of the text [map] is of: the body, a
// header or a footer, the notes, a text box.
List<WoParagraph> _allParagraphs(WoDocument document, WoTextMap map, WoCellRange? cells) {
  if (cells != null) return <WoParagraph>[for (final WoTableCell cell in cells.cells) ...cell.paragraphs];
  if (map.notes != null || map.box != null) return map.paragraphs;
  final String? part = map.story?.part;
  return (part == null ? document.body : document.headerFooter(part) ?? document.body).paragraphs.toList();
}

// The section [position] of [selection] is in, that of the page for text in
// a header or footer; -1 if it is in none.
int _sectionOf(WoDocument document, WoViewSelection selection, WoTextPosition position) {
  final WoTextMap map = selection.map;
  return map.story == null ? document.sectionIndexOf(position.paragraph) : map.pages[map.storyPage].sectionNumber - 1;
}

// A selection of more runs (paragraphs) is not looked at as a whole: it
// counts as mixed.
const int _maxRuns = 5000;

WoCharacterFormat _describe(WoRunFormat f) => WoCharacterFormat(
      bold: f.bold,
      italic: f.italic,
      strike: f.strike,
      underline: f.underline ?? 'none',
      verticalAlign: f.verticalAlign ?? 'baseline',
      font: f.font,
      fontSize: f.fontSize,
      color: f.color?.toUpperCase() ?? 'auto',
      highlight: f.highlight ?? 'none',
    );

WoCharacterFormat _common(WoCharacterFormat a, WoCharacterFormat b) {
  T? same<T>(T? x, T? y) => x == y ? x : null;
  return WoCharacterFormat(
    bold: same(a.bold, b.bold),
    italic: same(a.italic, b.italic),
    strike: same(a.strike, b.strike),
    underline: same(a.underline, b.underline),
    verticalAlign: same(a.verticalAlign, b.verticalAlign),
    font: same(a.font, b.font),
    fontSize: same(a.fontSize, b.fontSize),
    color: same(a.color, b.color),
    highlight: same(a.highlight, b.highlight),
  );
}

/// Paragraph formatting from the ribbon: gives the paragraphs of the
/// selection (the one of the caret if nothing is selected) [settings].
/// Returns the selection after it (on the same text). See
/// [woDeleteBackward] for the exception.
///
/// Nothing is done (no undo step) where the paragraphs have the values
/// already; then null is returned.
WoTextSelection? woFormatParagraphs(WoHistory history, WoViewSelection selection, WoParagraphSettings settings) {
  if (settings.isEmpty) return null;
  if (settings.indentSteps == null && settings.borders == null) {
    final WoParagraphSettings now = woParagraphFormatOf(history.document, selection);
    bool has<T>(T? wanted, T? current) => wanted == null || wanted == current;
    final int? line = settings.lineSpacing;
    if (has(settings.alignment, now.alignment) &&
        has(settings.indentLeft, now.indentLeft) &&
        has(settings.indentRight, now.indentRight) &&
        has(settings.indentFirstLine, now.indentFirstLine) &&
        has(settings.spaceBefore, now.spaceBefore) &&
        has(settings.spaceAfter, now.spaceAfter) &&
        has(settings.keepWithNext, now.keepWithNext) &&
        has(settings.keepLines, now.keepLines) &&
        has(settings.pageBreakBefore, now.pageBreakBefore) &&
        has(settings.widowControl, now.widowControl) &&
        (line == null || (line == now.lineSpacing && (settings.lineRule ?? 'auto') == now.lineRule)) &&
        has(settings.shading?.toUpperCase(), now.shading?.toUpperCase())) {
      return null;
    }
  }
  final WoCellRange? cells = woSelectedCells(history.document, selection);
  if (cells != null) {
    return _overCells(history, selection, cells, woTrMark('Paragraph'),
        (WoTextPoint a, WoTextPoint b, WoParagraph? _) => WoFormatParagraphs(a, b, settings));
  }
  final WoChange change = history.transact(woTrMark('Paragraph'),
      () => history.apply(WoFormatParagraphs(_point(selection.anchor), _point(selection.caret), settings)),
      selection: woSelectionOf(selection));
  // the formatted paragraphs are new nodes: the selection moves to them
  return _sameText(change, selection);
}

/// The paragraphs of [selection] that paragraph commands change, in
/// reading order: the last one is left out when the selection ends at its
/// start (as `WoFormatParagraphs` and `WoSetList` do). Empty where the
/// selection is in several texts or spans more than [_maxRuns] paragraphs.
List<WoParagraph> _selectedParagraphs(WoDocument document, WoViewSelection selection) {
  final WoCellRange? cells = woSelectedCells(document, selection);
  if (cells != null) {
    final List<WoParagraph> all = _allParagraphs(document, selection.map, cells);
    return all.length >= _maxRuns ? const <WoParagraph>[] : all;
  }
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final List<WoParagraph> all = _allParagraphs(document, selection.map, null);
  final int first = all.indexOf(start.paragraph);
  int last = all.indexOf(end.paragraph);
  if (first < 0 || last < first || last - first >= _maxRuns) return const <WoParagraph>[];
  if (last > first && end.offset == 0 && end.paragraph.text.isNotEmpty) last--;
  return all.sublist(first, last + 1);
}

/// The kind of list of the paragraphs of [selection] (the state of the
/// Bullets and Numbering buttons): that of all of them, null if they are
/// in no list or differ.
WoListKind? woListKindOfSelection(WoDocument document, WoViewSelection selection) {
  final List<WoParagraph> paragraphs = _selectedParagraphs(document, selection);
  if (paragraphs.isEmpty) return null;
  final WoListKind? kind = woListKindOf(document, paragraphs.first);
  for (final WoParagraph paragraph in paragraphs.skip(1)) {
    if (woListKindOf(document, paragraph) != kind) return null;
  }
  return kind;
}

/// The Bullets and Numbering buttons: takes the paragraphs of [selection]
/// out of their lists if they all are in a list of [kind], else puts them
/// into one (see `WoSetList`). Returns the selection after it (the same
/// text). See [woDeleteBackward] for the exception.
WoTextSelection woToggleList(WoHistory history, WoViewSelection selection, WoListKind kind) {
  final WoListKind? now = woListKindOfSelection(history.document, selection);
  final String label = kind == WoListKind.bullet ? woTrMark('Bullets') : woTrMark('Numbering');
  final WoCellRange? cells = woSelectedCells(history.document, selection);
  if (cells != null) {
    return _overCells(history, selection, cells, label, (WoTextPoint a, WoTextPoint b, WoParagraph? before) =>
        WoSetList(a, b, now == kind ? null : kind, continued: before));
  }
  final WoChange change = history.transact(label,
      () => history.apply(WoSetList(_point(selection.anchor), _point(selection.caret), now == kind ? null : kind)),
      selection: woSelectionOf(selection));
  return _sameText(change, selection);
}

// The selection after an edit of whole paragraphs: the same text in the
// new paragraph nodes.
WoTextSelection _sameText(WoChange change, WoViewSelection selection) {
  final List<WoParagraph> paragraphs = change.paragraphs;
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint first = (paragraph: paragraphs.first, offset: start.offset);
  final WoTextPoint last = (paragraph: paragraphs.last, offset: end.offset);
  return forward ? (anchor: first, caret: last) : (anchor: last, caret: first);
}

/// The style gallery: gives the paragraphs of [selection] the paragraph
/// style named [name] (see `WoSetParagraphStyle`, which adds Word's
/// built-in styles where the document lacks them). Returns the selection
/// after it (the same text), null if they all have that style already.
/// See [woDeleteBackward] for the exception.
WoTextSelection? woSetParagraphStyle(WoHistory history, WoViewSelection selection, String name) {
  if (woParagraphStyleOf(history.document, selection)?.toLowerCase() == name.toLowerCase()) return null;
  final WoCellRange? cells = woSelectedCells(history.document, selection);
  if (cells != null) {
    return _overCells(history, selection, cells, woTrMark('Style'),
        (WoTextPoint a, WoTextPoint b, WoParagraph? _) => WoSetParagraphStyle(a, b, name));
  }
  final WoChange change = history.transact(woTrMark('Style'),
      () => history.apply(WoSetParagraphStyle(_point(selection.anchor), _point(selection.caret), name)),
      selection: woSelectionOf(selection));
  return _sameText(change, selection);
}

/// The name of the paragraph style of all paragraphs of [selection] (as
/// the document writes it, e.g. "heading 1"; "Normal" in a document
/// without styles), null where they differ.
String? woParagraphStyleOf(WoDocument document, WoViewSelection selection) {
  final List<WoParagraph> paragraphs = _selectedParagraphs(document, selection);
  if (paragraphs.isEmpty) return null;
  String? nameOf(WoParagraph p) => document.formats.paragraphStyleName(p) ?? 'Normal';
  final String? name = nameOf(paragraphs.first);
  for (final WoParagraph paragraph in paragraphs.skip(1)) {
    if (nameOf(paragraph)?.toLowerCase() != name?.toLowerCase()) return null;
  }
  return name;
}

/// The paragraph formatting of [selection] as the ribbon shows it: the
/// values of all its paragraphs where they agree, null where they differ
/// ([WoParagraphSettings.lineRule] with [WoParagraphSettings.lineSpacing]).
WoParagraphSettings woParagraphFormatOf(WoDocument document, WoViewSelection selection) {
  final WoFormats formats = document.formats;
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoParagraph start = (forward ? selection.anchor : selection.caret).paragraph;
  final WoParagraph end = (forward ? selection.caret : selection.anchor).paragraph;
  WoParagraphSettings describe(WoParagraphFormat f) => WoParagraphSettings(
        alignment: f.alignment,
        indentLeft: f.indentLeft,
        indentRight: f.indentRight,
        indentFirstLine: f.indentFirstLine,
        spaceBefore: f.spaceBefore,
        spaceAfter: f.spaceAfter,
        lineSpacing: f.lineSpacing,
        lineRule: f.lineRule,
        shading: f.shading ?? 'none',
        keepWithNext: f.keepWithNext,
        keepLines: f.keepLines,
        pageBreakBefore: f.pageBreakBefore,
        widowControl: f.widowControl,
      );
  if (start == end) return describe(formats.paragraphFormat(start));
  final WoCellRange? cells = woSelectedCells(document, selection);
  final List<WoParagraph> all = _allParagraphs(document, selection.map, cells);
  final int first = cells != null ? 0 : all.indexOf(start);
  final int last = cells != null ? all.length - 1 : all.indexOf(end);
  if (first < 0 || last < first) return describe(formats.paragraphFormat(start));
  T? same<T>(T? x, T? y) => x == y ? x : null;
  WoParagraphSettings? result;
  if (last - first >= _maxRuns) return const WoParagraphSettings();
  for (int i = first; i <= last; i++) {
    final WoParagraphSettings f = describe(formats.paragraphFormat(all[i]));
    final WoParagraphSettings? r = result;
    result = r == null
        ? f
        : WoParagraphSettings(
            alignment: same(r.alignment, f.alignment),
            indentLeft: same(r.indentLeft, f.indentLeft),
            indentRight: same(r.indentRight, f.indentRight),
            indentFirstLine: same(r.indentFirstLine, f.indentFirstLine),
            spaceBefore: same(r.spaceBefore, f.spaceBefore),
            spaceAfter: same(r.spaceAfter, f.spaceAfter),
            lineSpacing: r.lineRule == f.lineRule ? same(r.lineSpacing, f.lineSpacing) : null,
            lineRule: same(r.lineRule, f.lineRule),
            shading: same(r.shading, f.shading),
            keepWithNext: same(r.keepWithNext, f.keepWithNext),
            keepLines: same(r.keepLines, f.keepLines),
            pageBreakBefore: same(r.pageBreakBefore, f.pageBreakBefore),
            widowControl: same(r.widowControl, f.widowControl),
          );
  }
  return result ?? describe(formats.paragraphFormat(start));
}

/// Where a break goes ([woInsertBreak]).
enum WoBreakKind {
  /// To the next page.
  page('page'),

  /// To the next column.
  column('column'),

  /// A new section on the next page.
  sectionNextPage('section_next_page'),

  /// A new section on the same page.
  sectionContinuous('section_continuous');

  const WoBreakKind(this.name);

  /// The name in the parameters of `insert.break`.
  final String name;
}

/// Insert → Breaks: replaces the selection by a break, as Word writes it:
/// a page break in a paragraph of its own, a column break at the start of
/// a new paragraph, a section break at the end of the text before it. With
/// [blankPage] two page breaks. Returns the selection after it. Throws a
/// [WoDocxException] in a table, a header or a footer.
WoTextSelection woInsertBreak(WoHistory history, WoViewSelection selection, WoBreakKind kind, {bool blankPage = false}) {
  final WoDocument document = history.document;
  if (document.cellOf(selection.anchor.paragraph) != null || document.cellOf(selection.caret.paragraph) != null) {
    throw const WoDocxException('no breaks in a table');
  }
  if (selection.map.story != null || selection.map.notes != null) {
    throw const WoDocxException('no breaks in a header, footer or note');
  }
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint after = history.transact(blankPage ? woTrMark('Blank page') : woTrMark('Insert break'), () {
    WoTextPoint at = _deleteSelected(history, selection, start, end);
    switch (kind) {
      case WoBreakKind.page:
        at = history.apply(WoInsertBreak.page(at.paragraph, at.offset)).caret;
        if (blankPage) at = history.apply(WoInsertBreak.page(at.paragraph, at.offset)).caret;
      case WoBreakKind.column:
        if (at.offset > 0) at = history.apply(WoSplitParagraph(at.paragraph, at.offset)).caret;
        at = history.apply(WoInsertText(at.paragraph, at.offset, '\x0E')).caret;
      case WoBreakKind.sectionNextPage || WoBreakKind.sectionContinuous:
        at = history.apply(WoInsertBreak.section(at.paragraph, at.offset)).caret;
        _continueSection(history, at, nextPage: kind == WoBreakKind.sectionNextPage);
    }
    return at;
  }, selection: woSelectionOf(selection));
  return _collapsed(after);
}

void _continueSection(WoHistory history, WoTextPoint at, {bool nextPage = false}) {
  history.apply(WoContinueSection(history.document.sectionIndexOf(at.paragraph),
      startType: nextPage ? 'nextPage' : 'continuous', caret: at));
}

/// Layout → Columns: gives the sections of [selection] [count] columns of
/// the same width. If text is selected that is only a part of a section, its
/// paragraphs become a section of their own on the same page, as in Word
/// (which splits paragraphs selected in part). Returns the same text,
/// selected.
WoTextSelection woSetColumns(WoHistory history, WoViewSelection selection, int count) {
  final WoDocument document = history.document;
  final WoTextSelection points = woSelectionOf(selection);
  final WoPageSetup setup = WoPageSetup(columns: count);
  final bool collapsed = points.anchor == points.caret;
  final int section = document.sectionIndexOf(points.caret.paragraph);
  if (collapsed || section < 0 || document.sectionIndexOf(points.anchor.paragraph) != section) {
    return woSetPageSetup(history, selection, setup);
  }
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final List<WoBlock> blocks = document.sections[section].blocks;
  final WoParagraph start = (forward ? points.anchor : points.caret).paragraph;
  final WoParagraph end = (forward ? points.caret : points.anchor).paragraph;
  final int from = blocks.indexOf(start);
  final int to = blocks.indexOf(end);
  if (from < 0 || to < 0 || from == 0 && to == blocks.length - 1) return woSetPageSetup(history, selection, setup);
  // the edits make new paragraphs: they are found again by their number
  final List<WoParagraph> all = document.paragraphs.toList();
  int first = all.indexOf(start);
  int last = all.indexOf(end);
  WoParagraph paragraph(int index) => document.paragraphs.elementAt(index);
  return history.transact(woTrMark('Columns'), () {
    if (to < blocks.length - 1) {
      history.apply(WoInsertBreak.sectionAfter(paragraph(last)));
      _continueSection(history, (paragraph: paragraph(last + 1), offset: 0));
    }
    if (from > 0) {
      if (blocks[from - 1] is WoParagraph) {
        history.apply(WoInsertBreak.sectionAfter(paragraph(first - 1)));
      } else {
        // behind a table the section before ends with an empty paragraph
        history.apply(WoInsertBreak.section(paragraph(first), 0));
        first++;
        last++;
      }
      _continueSection(history, (paragraph: paragraph(first), offset: 0));
    }
    final WoTextPoint a = (paragraph: paragraph(first), offset: (forward ? points.anchor : points.caret).offset);
    final WoTextPoint b = (paragraph: paragraph(last), offset: (forward ? points.caret : points.anchor).offset);
    history.apply(WoSetPageSetup(document.sectionIndexOf(a.paragraph), setup, caret: forward ? b : a));
    return (anchor: forward ? a : b, caret: forward ? b : a);
  }, selection: points);
}

/// Page setup (Layout tab): gives the sections of [selection] the paper
/// size, orientation, margins and columns of [setup] (see `WoSetPageSetup`), one
/// undo step. Returns the selection, unchanged (the text does not change).
/// Throws a [WoDocxException] when the margins leave too little room for
/// the text; nothing is changed then.
WoTextSelection woSetPageSetup(WoHistory history, WoViewSelection selection, WoPageSetup setup) {
  final WoDocument document = history.document;
  final WoTextSelection points = woSelectionOf(selection);
  final int a = _sectionOf(document, selection, selection.anchor);
  final int b = _sectionOf(document, selection, selection.caret);
  final int last = document.sections.length - 1;
  final int first = a < 0 || b < 0 ? last : (a < b ? a : b);
  final int end = a < 0 || b < 0 ? last : (a < b ? b : a);
  history.transact(woTrMark('Page setup'), () {
    for (int section = first; section <= end; section++) {
      history.apply(WoSetPageSetup(section, setup, caret: points.caret));
    }
  }, selection: points);
  return points;
}

/// The page setup of the section of the caret, as the menus show it.
WoSectionProperties woPageSetupOf(WoDocument document, WoViewSelection selection) {
  final List<WoSection> sections = document.sections;
  final int index = _sectionOf(document, selection, selection.caret);
  return sections[index < 0 ? sections.length - 1 : index].properties;
}
