import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_hyphen/wo_hyphen.dart';
import 'package:wo_layout/wo_layout.dart';

const WoRunFormat english =
    WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20, language: 'en-US');

// Liang's example patterns: hy-phen-ation.
final WoHyphenator liang = WoHyphenator.fromPatterns(
  <String>['hy3ph', 'he2n', 'hena4', 'hen5at', '1na', 'n2at', '1tio', '2io', 'o2n'],
  leftMin: 2,
  rightMin: 2,
);

WoHyphenation settings({int zone = 0, int limit = 0, bool capitals = true}) => WoHyphenation(
      hyphenatorFor: (String language) => woHyphenationPatternsFor(language) == 'en-us' ? liang : null,
      zone: zone,
      consecutiveLimit: limit,
      capitals: capitals,
    );

// Width of [pieces] measured one by one, as the layout measures fragments.
int w(List<String> pieces) {
  final WoFontMetrics m = woFontMetrics('Arial')!;
  return pieces.fold(0, (int sum, String p) => sum + m.unitsToTwips(m.widthOf(p), 20));
}

List<List<String>> lines(String text, int width,
    {WoHyphenation? hyphenation, WoRunFormat format = english, bool suppress = false}) {
  final WoParagraphLayout l = woLayoutParagraph(
    format: WoParagraphFormat(suppressAutoHyphens: suppress),
    runs: <WoLayoutRun>[(text: text, format: format)],
    markFormat: format,
    width: width,
    hyphenation: hyphenation,
  );
  return <List<String>>[
    for (final WoLayoutLine line in l.lines)
      <String>[
        for (final WoLayoutBox b in line.boxes)
          if (b.kind != WoBoxKind.space) b.text,
      ],
  ];
}

void main() {
  final int width = w(<String>['A', ' ', 'hyphen', '-']) + 5;

  test('a word that does not fit is hyphenated', () {
    expect(w(<String>['A', ' ', 'hyphenation']), greaterThan(width));
    expect(lines('A hyphenation', width, hyphenation: settings()), <List<String>>[
      <String>['A', 'hyphen', '-'],
      <String>['ation'],
    ]);
    // Without hyphenation, or suppressed in the paragraph, the word goes
    // to the next line (where it is too long and broken anywhere).
    List<String> first(List<List<String>> l) => l.first;
    expect(first(lines('A hyphenation', width)), <String>['A']);
    expect(first(lines('A hyphenation', width, hyphenation: settings(), suppress: true)), <String>['A']);
    // No language, or one without patterns.
    expect(first(lines('A hyphenation', width, hyphenation: settings(),
        format: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20))), <String>['A']);
    expect(first(lines('A hyphenation', width, hyphenation: settings(),
        format: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20, language: 'ja-JP'))), <String>['A']);
  });

  test('the last place that fits', () {
    final int wide = w(<String>['A', ' ', 'hyphenat', '-']) + 5;
    expect(lines('A hyphenation', wide, hyphenation: settings()).first, <String>['A', 'hyphen', '-']);
    final int narrow = w(<String>['A', ' ', 'hy', '-']) + 5;
    expect(lines('A hyphenation', narrow, hyphenation: settings()).first, <String>['A', 'hy', '-']);
  });

  test('hyphenation zone', () {
    // Wrapping would leave the width of " hyphen-" free.
    final int free = width - w(<String>['A']);
    expect(lines('A hyphenation', width, hyphenation: settings(zone: free - 1)).first, <String>['A', 'hyphen', '-']);
    expect(lines('A hyphenation', width, hyphenation: settings(zone: free)).first, <String>['A']);
  });

  test('punctuation stays with the word, capitals', () {
    expect(lines('A hyphenation,', width, hyphenation: settings()), <List<String>>[
      <String>['A', 'hyphen', '-'],
      <String>['ation,'],
    ]);
    final int capsWidth = w(<String>['A', ' ', 'HYPHEN', '-']) + 5;
    expect(lines('A HYPHENATION', capsWidth, hyphenation: settings()).first, <String>['A', 'HYPHEN', '-']);
    expect(lines('A HYPHENATION', capsWidth, hyphenation: settings(capitals: false)).first, <String>['A']);
    // Words with digits are not hyphenated.
    expect(lines('A hyphen2ation', width, hyphenation: settings()).first, <String>['A']);
  });

  test('limit of lines in a row ending with a hyphen', () {
    // Wide enough for "ation hyphen-" (and "A hyphen-"), not for "A hyphenation".
    final int two = w(<String>['ation', ' ', 'hyphen', '-']) + 2;
    expect(two, lessThan(w(<String>['A', ' ', 'hyphenation'])));
    expect(two, greaterThanOrEqualTo(w(<String>['A', ' ', 'hyphen', '-'])));
    const String text = 'A hyphenation hyphenation';
    expect(lines(text, two, hyphenation: settings()), <List<String>>[
      <String>['A', 'hyphen', '-'],
      <String>['ation', 'hyphen', '-'],
      <String>['ation'],
    ]);
    expect(lines(text, two, hyphenation: settings(limit: 1)), <List<String>>[
      <String>['A', 'hyphen', '-'],
      <String>['ation'],
      <String>['hyphenation'],
    ]);
  });

  test('the box offsets cover the word', () {
    final WoParagraphLayout l = woLayoutParagraph(
      format: const WoParagraphFormat(),
      runs: <WoLayoutRun>[(text: 'A hyphenation', format: english)],
      markFormat: english,
      width: width,
      hyphenation: settings(),
    );
    final List<WoLayoutBox> first = l.lines.first.boxes;
    expect((first[2].start, first[2].length, first[3].start, first[3].length), (2, 6, 8, 0));
    expect((l.lines[1].boxes.single.start, l.lines[1].boxes.single.length), (8, 5));
  });

  test('settings of a document', () {
    expect(WoHyphenation.of(WoDocument.blank(), (String l) => liang), isNull);
  });
}
