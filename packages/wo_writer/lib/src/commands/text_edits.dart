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
    WoTextPoint at = _point(start);
    if (start != end) {
      at = history.apply(WoDeleteText(at, _point(end))).caret;
    }
    if (text.isEmpty) return at;
    final WoTextPoint typed = history.apply(WoInsertText(at.paragraph, at.offset, text)).caret;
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
  final WoChange change = history.transact(label, () => history.apply(WoDeleteText(_point(start), _point(end))),
      selection: woSelectionOf(selection),
      // characters deleted one after another undo together, as in Word
      mergeKey: selected ? null : key);
  return _collapsed(change.caret);
}

/// The selected text as plain text for the clipboard: paragraphs and line
/// breaks end with `\n`, tabs stay; drawings and other objects, page
/// breaks and soft hyphens are left out, a non-breaking hyphen becomes
/// `-`. Empty for an empty selection.
String woSelectedText(WoViewSelection selection) {
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  if (start == end) return '';
  final int first = map.indexOf(start.paragraph);
  final int last = map.indexOf(end.paragraph);
  if (first < 0 || last < 0) return '';
  final StringBuffer out = StringBuffer();
  for (int i = first; i <= last; i++) {
    final String text = map.paragraphs[i].text;
    final int from = i == first ? start.offset : 0;
    final int to = i == last ? end.offset : text.length;
    for (final int c in text.substring(from.clamp(0, text.length), to.clamp(from, text.length)).runes) {
      switch (c) {
        case 0x0C || 0x00AD || 0xFFFC:
          break;
        case 0x2011:
          out.write('-');
        default:
          out.writeCharCode(c);
      }
    }
    if (i < last) out.write('\n');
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
WoTextSelection woPasteFragment(WoHistory history, WoViewSelection selection, WoFragment fragment) {
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint after = history.transact(woTrMark('Paste'), () {
    WoTextPoint at = _point(start);
    if (start != end) {
      at = history.apply(WoDeleteText(at, _point(end))).caret;
    }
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
        target = (paragraph: merged, offset: cutStart.offset + (beyond > 0 ? beyond : 0));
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
  final List<String> lines = <String>[
    for (final String line in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n'))
      String.fromCharCodes(line.runes.where((int c) => c == 0x09 || (c >= 0x20 && c != 0x7F && c != 0xFFFC))),
  ];
  if (lines.length == 1 && lines.single.isEmpty) return null;
  final WoTextMap map = selection.map;
  final bool forward = map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final WoTextPoint after = history.transact(woTrMark('Paste'), () {
    WoTextPoint at = _point(start);
    if (start != end) {
      at = history.apply(WoDeleteText(at, _point(end))).caret;
    }
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].isNotEmpty) {
        at = history.apply(WoInsertText(at.paragraph, at.offset, lines[i])).caret;
      }
      if (i < lines.length - 1) {
        at = history.apply(WoSplitParagraph(at.paragraph, at.offset)).caret;
      }
    }
    return at;
  }, selection: woSelectionOf(selection));
  return _collapsed(after);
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
    WoTextPoint at = _point(start);
    if (start != end) {
      at = history.apply(WoDeleteText(at, _point(end))).caret;
    }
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
  final List<WoParagraph> all = document.body.paragraphs.toList();
  final int first = all.indexOf(start.paragraph);
  final int last = all.indexOf(end.paragraph);
  if (first < 0 || last < first) return const WoCharacterFormat();
  WoCharacterFormat? result;
  int counted = 0;
  for (int i = first; i <= last; i++) {
    final WoParagraph paragraph = all[i];
    final int from = i == first ? start.offset : 0;
    final int to = i == last ? end.offset : 1 << 30;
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
  if (settings.indentSteps == null) {
    final WoParagraphSettings now = woParagraphFormatOf(history.document, selection);
    bool has<T>(T? wanted, T? current) => wanted == null || wanted == current;
    final int? line = settings.lineSpacing;
    if (has(settings.alignment, now.alignment) &&
        has(settings.indentLeft, now.indentLeft) &&
        has(settings.indentRight, now.indentRight) &&
        has(settings.indentFirstLine, now.indentFirstLine) &&
        has(settings.spaceBefore, now.spaceBefore) &&
        has(settings.spaceAfter, now.spaceAfter) &&
        (line == null || (line == now.lineSpacing && (settings.lineRule ?? 'auto') == now.lineRule)) &&
        has(settings.shading?.toUpperCase(), now.shading?.toUpperCase())) {
      return null;
    }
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
/// selection is not in the body or spans more than [_maxRuns] paragraphs.
List<WoParagraph> _selectedParagraphs(WoDocument document, WoViewSelection selection) {
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition start = forward ? selection.anchor : selection.caret;
  final WoTextPosition end = forward ? selection.caret : selection.anchor;
  final List<WoParagraph> all = document.body.paragraphs.toList();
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
  final WoChange change = history.transact(kind == WoListKind.bullet ? woTrMark('Bullets') : woTrMark('Numbering'),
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
      );
  if (start == end) return describe(formats.paragraphFormat(start));
  final List<WoParagraph> all = document.body.paragraphs.toList();
  final int first = all.indexOf(start);
  final int last = all.indexOf(end);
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
          );
  }
  return result ?? describe(formats.paragraphFormat(start));
}

/// Page setup (Layout tab): gives the sections of [selection] the paper
/// size, orientation and margins of [setup] (see `WoSetPageSetup`), one
/// undo step. Returns the selection, unchanged (the text does not change).
/// Throws a [WoDocxException] when the margins leave too little room for
/// the text; nothing is changed then.
WoTextSelection woSetPageSetup(WoHistory history, WoViewSelection selection, WoPageSetup setup) {
  final WoDocument document = history.document;
  final WoTextSelection points = woSelectionOf(selection);
  final int a = document.sectionIndexOf(points.anchor.paragraph);
  final int b = document.sectionIndexOf(points.caret.paragraph);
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
  final int index = document.sectionIndexOf(selection.caret.paragraph);
  return sections[index < 0 ? sections.length - 1 : index].properties;
}
