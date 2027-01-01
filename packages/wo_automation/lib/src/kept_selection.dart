// The selection of the user while a program changes the document.

part of '../wo_automation.dart';

/// Remembers a selection by the ids of its paragraphs, to find it again after
/// changes made elsewhere in the document: it stays on its text, also when text
/// is inserted or deleted before it in the same paragraph. An end whose
/// paragraph has gone moves to the end of the one before.
///
/// ```dart
/// final WoKeptSelection kept = WoKeptSelection(document, selection);
/// history.apply(edit);
/// show(kept.restore());
/// ```
class WoKeptSelection {
  /// Remembers [selection] in [document]; null stands for the start.
  WoKeptSelection(this.document, WoTextSelection? selection) {
    if (selection == null) return;
    document.ensureParaIds();
    _part = document.partOf(selection.caret.paragraph);
    _order = <String>[
      for (final String part in _parts)
        for (final WoParagraph p in _partParagraphs(document, part)) p.paraId ?? '',
    ];
    _anchor = _keep(selection.anchor);
    _caret = _keep(selection.caret);
  }

  /// The document.
  final WoDocument document;

  String? _part;
  List<String> _order = const <String>[];
  (String, String, int)? _anchor;
  (String, String, int)? _caret;

  static (String, String, int) _keep(WoTextPoint p) => (p.paragraph.paraId ?? '', p.paragraph.text, p.offset);

  /// The selection in the document as it is now.
  WoTextSelection restore() {
    final Map<String, WoParagraph> now = <String, WoParagraph>{
      for (final String part in _parts)
        for (final WoParagraph p in _partParagraphs(document, part)) p.paraId ?? '': p,
    };
    final WoTextPoint caret = _find(_caret, now) ?? (paragraph: document.paragraphs.first, offset: 0);
    final WoTextPoint anchor = _find(_anchor, now) ?? caret;
    final bool together = document.partOf(anchor.paragraph) == document.partOf(caret.paragraph) &&
        document.textBoxOf(anchor.paragraph) == document.textBoxOf(caret.paragraph);
    return (anchor: together ? anchor : caret, caret: caret);
  }

  WoTextPoint? _find((String, String, int)? kept, Map<String, WoParagraph> now) {
    if (kept == null) return null;
    final (String id, String before, int offset) = kept;
    final WoParagraph? same = now[id];
    if (same != null) return (paragraph: same, offset: _moved(before, same.text, offset));
    for (int i = _order.indexOf(id) - 1; i >= 0; i--) {
      final WoParagraph? earlier = now[_order[i]];
      if (earlier != null && document.partOf(earlier) == _part) {
        return (paragraph: earlier, offset: earlier.text.length);
      }
    }
    return null;
  }

  // Where [offset] of the text [before] is in the text [after]: what is the
  // same at the start and at the end stays with its text.
  static int _moved(String before, String after, int offset) {
    if (before == after) return offset;
    final int shorter = before.length < after.length ? before.length : after.length;
    int start = 0;
    while (start < shorter && before.codeUnitAt(start) == after.codeUnitAt(start)) {
      start++;
    }
    if (offset <= start) return offset;
    int end = 0;
    while (end < shorter - start &&
        before.codeUnitAt(before.length - 1 - end) == after.codeUnitAt(after.length - 1 - end)) {
      end++;
    }
    if (offset >= before.length - end) return offset + after.length - before.length;
    return after.length - end;
  }
}
