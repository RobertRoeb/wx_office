// Smart spaces: the spaces around whole words that are moved or copied
// (Word's "Use smart cut and paste").

part of 'caret.dart';

/// What to cut and what to insert elsewhere when the text from [start] to
/// [end] of [text] (a paragraph) is moved, so that one space stays between
/// the words around it. Null if it is not made of whole words (part of a
/// word, only spaces or punctuation): then it is moved as it is.
///
/// - `coreStart`, `coreEnd`: the words without the spaces at their ends,
///   the text to insert (with the spaces of [woSmartInsertSpaces])
/// - `cutStart`, `cutEnd`: the text to delete, with one of the two spaces
///   that would be left, or without one that is needed
///
/// ```dart
/// woSmartCut('one two three', 4, 7);   // cut 4..8 ("two "), core 4..7
/// woSmartCut('one two.', 4, 7);        // cut 3..7 (" two"), core 4..7
/// ```
({int cutStart, int cutEnd, int coreStart, int coreEnd})? woSmartCut(String text, int start, int end) {
  int coreStart = start;
  int coreEnd = end;
  while (coreStart < coreEnd && text.codeUnitAt(coreStart) == 0x20) {
    coreStart++;
  }
  while (coreEnd > coreStart && text.codeUnitAt(coreEnd - 1) == 0x20) {
    coreEnd--;
  }
  bool word(int i) => i >= 0 && i < text.length && _classOf(text.codeUnitAt(i)) == _CharClass.word;
  if (word(coreStart - 1) && word(coreStart) || word(coreEnd - 1) && word(coreEnd)) return null;
  bool hasWord = false;
  for (int i = coreStart; i < coreEnd && !hasWord; i++) {
    hasWord = word(i);
  }
  if (!hasWord) return null;

  int cutStart = start;
  int cutEnd = end;
  final int? left = start > 0 ? text.codeUnitAt(start - 1) : null;
  final int? right = end < text.length ? text.codeUnitAt(end) : null;
  if (coreStart == start && coreEnd == end) {
    if (right == 0x20 && (left == null || _classOf(left) == _CharClass.space || _opening.contains(left))) {
      cutEnd++;
    } else if (left == 0x20 &&
        (right == null || _classOf(right) == _CharClass.space || _closing.contains(right))) {
      cutStart--;
    }
  } else if (_needsSpace(left, right)) {
    // the spaces on both sides were selected: one stays
    if (coreEnd < end) {
      cutEnd--;
    } else {
      cutStart++;
    }
  }
  return (cutStart: cutStart, cutEnd: cutEnd, coreStart: coreStart, coreEnd: coreEnd);
}

/// Whether a space is needed before and after [words] (whole words, the
/// core of [woSmartCut]) when they are inserted at [offset] of [text].
({bool before, bool after}) woSmartInsertSpaces(String text, int offset, String words) {
  if (words.isEmpty) return (before: false, after: false);
  return (
    before: _needsSpace(offset > 0 ? text.codeUnitAt(offset - 1) : null, words.codeUnitAt(0)),
    after: _needsSpace(
        words.codeUnitAt(words.length - 1), offset < text.length ? text.codeUnitAt(offset) : null),
  );
}

// Punctuation with a space only before it or only after it. Quotation
// marks are left out: which one opens depends on the language.
final Set<int> _opening = '([{„'.codeUnits.toSet();
final Set<int> _closing = '.,;:!?…)]}'.codeUnits.toSet();

// Whether [left] and [right] are to be separated by a space (null: the
// start or end of the paragraph).
bool _needsSpace(int? left, int? right) =>
    left != null &&
    right != null &&
    (_isSpacedWord(left) || _closing.contains(left)) &&
    (_isSpacedWord(right) || _opening.contains(right));

// Letters and digits of the scripts that write spaces between words: not
// Thai, Lao, Khmer, Myanmar, Chinese and Japanese (Korean does), nor
// characters beyond the BMP (rare ideographs, emoji).
bool _isSpacedWord(int unit) =>
    _classOf(unit) == _CharClass.word &&
    !(unit >= 0x0E00 && unit <= 0x0EFF ||
        unit >= 0x1000 && unit <= 0x109F ||
        unit >= 0x1780 && unit <= 0x17FF ||
        unit >= 0x2E80 && unit <= 0x9FFF ||
        unit >= 0xD800 && unit <= 0xDFFF ||
        unit >= 0xF900 && unit <= 0xFAFF ||
        unit >= 0xFF00 && unit <= 0xFFEF);
