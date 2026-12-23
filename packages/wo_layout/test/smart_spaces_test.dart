import 'package:test/test.dart';
import 'package:wo_layout/wo_layout.dart';

// Moves the text between [ and ] to | (as woDropText of wo_writer does).
String move(String marked) {
  final String plain = marked.replaceAll(RegExp(r'[\[\]|]'), '');
  int at(String mark) =>
      marked.substring(0, marked.indexOf(mark)).replaceAll(RegExp(r'[\[\]|]'), '').length;
  final int start = at('[');
  final int end = at(']');
  int to = at('|');
  final ({int cutStart, int cutEnd, int coreStart, int coreEnd})? cut = woSmartCut(plain, start, end);
  final int cutStart = cut?.cutStart ?? start;
  final int cutEnd = cut?.cutEnd ?? end;
  final String words = plain.substring(cut?.coreStart ?? start, cut?.coreEnd ?? end);
  final String rest = plain.replaceRange(cutStart, cutEnd, '');
  to = to >= cutEnd ? to - (cutEnd - cutStart) : (to > cutStart ? cutStart : to);
  final ({bool before, bool after}) spaces =
      cut == null ? (before: false, after: false) : woSmartInsertSpaces(rest, to, words);
  return rest.replaceRange(to, to, '${spaces.before ? ' ' : ''}$words${spaces.after ? ' ' : ''}');
}

void main() {
  test('a word without its spaces', () {
    expect(move('one [two] three |four'), 'one three two four');
    expect(move('one [two] three| four'), 'one three two four');
    expect(move('|one [two] three'), 'two one three');
    expect(move('one [two] three|'), 'one three two');
    expect(move('[one] two three|'), 'two three one');
    expect(move('|one two [three]'), 'three one two');
  });

  test('a word with the space after or before it, or both', () {
    expect(move('one [two ]three |four'), 'one three two four');
    expect(move('one [two ]three|'), 'one three two');
    expect(move('one[ two] three| four'), 'one three two four');
    expect(move('one[ two ]three| four'), 'one three two four');
    expect(move('|one[ two]'), 'two one');
  });

  test('punctuation', () {
    expect(move('one [two], three| four'), 'one, three two four');
    expect(move('|one two [three].'), 'three one two.');
    expect(move('[one] two three|.'), 'two three one.');
    expect(move('([one] two) three|'), '(two) three one');
    expect(move('one [two] (|three)'), 'one (two three)');
    expect(move('one [two, three] four|'), 'one four two, three');
    expect(move('one,[ two ]three|'), 'one, three two');
  });

  test('other text is moved as it is', () {
    expect(move('one t[w]o three|'), 'one to threew');
    expect(move('one[,] two| three'), 'one two, three');
    expect(move('one[ ]two| three'), 'onetwo  three');
    // no spaces between Chinese words
    expect(move('漢字|。[世界]'), '漢字世界。');
  });

  test('line breaks and tabs', () {
    expect(move('one [two]\nthree|'), 'one\nthree two');
    expect(move('one\t[two] three|'), 'one\tthree two');
    expect(move('[one] two\n|'), 'two\none');
  });
}
