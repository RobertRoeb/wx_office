// Letters with combining accents.

part of '../wo_fonts.dart';

final Map<(int, int), int> _woComposed = <(int, int), int>{
  for (int i = 0; i < _woCompositions.length; i += 3)
    (_woCompositions.codeUnitAt(i), _woCompositions.codeUnitAt(i + 1)): _woCompositions.codeUnitAt(i + 2),
};

/// Whether [codePoint] is a combining accent (U+0300 to U+036F): drawn on
/// the letter before it, without a width of its own. Text from macOS (file
/// names) and from some keyboards has `e` + U+0301 instead of `é`.
bool woIsCombiningMark(int codePoint) => codePoint >= 0x300 && codePoint <= 0x36F;

/// The number of characters of [text] as they are seen: a letter with its
/// combining accents counts once.
int woVisibleLength(String text) {
  int count = 0;
  for (final int rune in text.runes) {
    if (!woIsCombiningMark(rune)) count++;
  }
  return count;
}

/// Replaces letters with combining accents in [text] by the characters that
/// Unicode has for both (`e` + U+0301 → `é`), as far as [has] accepts the
/// character; the accents that are left stay behind their letter.
String woCompose(String text, bool Function(int codePoint) has) {
  if (!text.runes.any(woIsCombiningMark)) return text;
  final List<int> runes = text.runes.toList();
  final StringBuffer out = StringBuffer();
  int i = 0;
  while (i < runes.length) {
    final int letter = runes[i++];
    final int first = i;
    while (i < runes.length && woIsCombiningMark(runes[i])) {
      i++;
    }
    if (first == i) {
      out.writeCharCode(letter);
      continue;
    }
    final List<int> marks = _inOrder(runes.sublist(first, i));
    // The best result may need a step that the font lacks.
    (int, List<int>) result = _composeOne(letter, marks, (_) => true);
    if (!has(result.$1)) result = _composeOne(letter, marks, has);
    out.writeCharCode(result.$1);
    result.$2.forEach(out.writeCharCode);
  }
  return out.toString();
}

int _combiningClass(int mark) => _woCombiningClasses[mark - 0x300];

// Canonical order: by class, those of the same class (which are stacked)
// and those of class 0 stay in their order.
List<int> _inOrder(List<int> marks) {
  for (int i = 1; i < marks.length; i++) {
    final int c = _combiningClass(marks[i]);
    if (c == 0) continue;
    for (int k = i; k > 0 && _combiningClass(marks[k - 1]) > c; k--) {
      final int mark = marks[k];
      marks[k] = marks[k - 1];
      marks[k - 1] = mark;
    }
  }
  return marks;
}

(int, List<int>) _composeOne(int letter, List<int> marks, bool Function(int codePoint) has) {
  int result = letter;
  final List<int> left = <int>[];
  for (final int mark in marks) {
    final int? both = _woComposed[(result, mark)];
    // An accent of the same class between them keeps them apart.
    final bool blocked = left.isNotEmpty && _combiningClass(left.last) >= _combiningClass(mark);
    if (both != null && !blocked && has(both)) {
      result = both;
    } else {
      left.add(mark);
    }
  }
  return (result, left);
}
