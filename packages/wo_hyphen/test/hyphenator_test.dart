import 'package:test/test.dart';
import 'package:wo_hyphen/wo_hyphen.dart';

void main() {
  // The example of Liang's thesis: hy-phen-ation with a few patterns.
  final WoHyphenator liang = WoHyphenator.fromPatterns(
    <String>['hy3ph', 'he2n', 'hena4', 'hen5at', '1na', 'n2at', '1tio', '2io', 'o2n'],
    leftMin: 2,
    rightMin: 2,
  );

  test('Liang', () {
    expect(liang.hyphenate('hyphenation'), 'hy-phen-ation');
    expect(liang.positions('hyphenation'), <int>[2, 6]);
    expect(liang.hyphenate('HYPHENATION'), 'HY-PHEN-ATION'); // case does not matter
  });

  test('minimum characters before and after a hyphen', () {
    final WoHyphenator h = WoHyphenator.fromPatterns(<String>['1b', '1c', '1d', '1e'], leftMin: 2, rightMin: 3);
    expect(h.hyphenate('abcde'), 'ab-cde');
    expect(h.hyphenate('abcd'), 'abcd');
  });

  test('word boundary patterns and exceptions', () {
    final WoHyphenator h = WoHyphenator.fromPatterns(<String>['.ab1c', '1d'],
        exceptions: <String>['ta-ble'], leftMin: 1, rightMin: 1);
    expect(h.hyphenate('abcd'), 'ab-c-d');
    expect(h.hyphenate('xabcd'), 'xabc-d');
    expect(h.hyphenate('Table'), 'Ta-ble');
  });

  test('characters outside the BMP give UTF-16 offsets', () {
    final WoHyphenator h = WoHyphenator.fromPatterns(<String>['1b'], leftMin: 1, rightMin: 1);
    expect(h.positions('\u{1D400}ab'), <int>[3]);
  });

  test('pattern file', () {
    const String file = '% licence\n\nwo-hyphen 1\nid xx\nhyphenmin 1 1\npatterns\n1b\nexceptions\nc-d\n';
    final WoHyphenator h = WoHyphenator.parse(file);
    expect((h.id, h.leftMin, h.rightMin, h.patternCount), ('xx', 1, 1, 1));
    expect(h.hyphenate('ab'), 'a-b');
    expect(h.hyphenate('cd'), 'c-d');
    expect(() => WoHyphenator.parse('patterns\n1b\n'), throwsA(isA<WoHyphenationException>()));
    expect(() => WoHyphenator.parse('wo-hyphen 1\nid x\n'), throwsA(isA<WoHyphenationException>()));
  });

  test('languages', () {
    expect(woHyphenationPatternsFor('de-DE'), 'de-1996');
    expect(woHyphenationPatternsFor('de-CH'), 'de-1996');
    expect(woHyphenationPatternsFor('en-US'), 'en-us');
    expect(woHyphenationPatternsFor('en'), 'en-us');
    expect(woHyphenationPatternsFor('en-GB'), 'en-gb');
    expect(woHyphenationPatternsFor('en_AU'), 'en-gb');
    expect(woHyphenationPatternsFor('fr-CA'), 'fr');
    expect(woHyphenationPatternsFor('ja-JP'), isNull);
  });
}
