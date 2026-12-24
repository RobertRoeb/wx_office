import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';

// Arial (Liberation Sans) 10 pt: A = 1366, space = 569 units of 2048.
const WoRunFormat arial = WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20);

WoParagraphLayout layout(String text, int width,
        {WoParagraphFormat format = const WoParagraphFormat(), WoRunFormat run = arial}) =>
    woLayoutParagraph(
      format: format,
      runs: <WoLayoutRun>[(text: text, format: run)],
      markFormat: run,
      width: width,
    );

List<String> words(WoLayoutLine line) => <String>[
      for (final WoLayoutBox b in line.boxes)
        if (b.kind == WoBoxKind.text || b.kind == WoBoxKind.hyphen) b.text,
    ];

void main() {
  test('widths in twips', () {
    final WoParagraphLayout l = layout('AV A', 10000);
    final List<WoLayoutBox> boxes = l.lines.single.boxes;
    expect(boxes.map((WoLayoutBox b) => b.kind).toList(),
        <WoBoxKind>[WoBoxKind.text, WoBoxKind.space, WoBoxKind.text]);
    expect(boxes[0].width, 267); // 2732 units at 10 pt = 266.8
    expect(boxes[1].width, 56); // 569 units = 55.6
    expect(boxes[2].x, 267 + 56);
    // With kerning from 8 pt on: AV = 2732 - 152 units = 251.9.
    const WoRunFormat kerned = WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20, kern: 16);
    expect(layout('AV', 10000, run: kerned).lines.single.boxes.single.width, 252);
  });

  test('wraps after spaces, trailing spaces hang', () {
    // "AAAA " is 534 + 56; three words need 3 * 534 + 2 * 56 = 1714.
    expect(layout('AAAA AAAA AAAA', 1714).lines, hasLength(1));
    final WoParagraphLayout l = layout('AAAA AAAA AAAA', 1713);
    expect(l.lines.map(words).toList(), <List<String>>[<String>['AAAA', 'AAAA'], <String>['AAAA']]);
    expect(l.lines.first.end, 'wrap');
    expect(l.lines.last.end, 'paragraph');
    expect(l.lines.first.boxes.last.kind, WoBoxKind.space);
    expect(l.lines[1].boxes.first.x, 0);
    expect(l.lines[1].boxes.first.start, 10);
  });

  test('breaks after hyphens and dashes, not at no-break hyphens', () {
    expect(layout('AAAA-AAAA', 700).lines.map(words).toList(),
        <List<String>>[<String>['AAAA-'], <String>['AAAA']]);
    // No break at a no-break hyphen: the word is broken between characters.
    expect(layout('AAAA\u2011AAAA', 1000).lines.first.boxes.single.text, startsWith('AAAA\u2011A'));
    expect(layout('AAAA\u2014AAAA', 800).lines.map(words).toList().first, <String>['AAAA\u2014']);
  });

  test('a soft hyphen shows a hyphen only where the line breaks', () {
    expect(layout('AAAA\u00ADAAAA', 2000).lines.single.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.hyphen),
        isEmpty);
    final WoParagraphLayout l = layout('AAAA\u00ADAAAA', 700);
    expect(l.lines.map(words).toList(), <List<String>>[<String>['AAAA', '-'], <String>['AAAA']]);
    expect(l.lines.first.boxes.last.start, 4);
  });

  test('a word longer than the line is broken between characters', () {
    final WoParagraphLayout l = layout('AAAAAAAAAA', 500);
    expect(l.lines.map(words).toList(),
        <List<String>>[<String>['AAA'], <String>['AAA'], <String>['AAA'], <String>['A']]);
    expect(l.lines[1].boxes.single.start, 3);
  });

  test('line breaks and page breaks', () {
    final WoParagraphLayout l = layout('A\nA\fA\n', 10000);
    expect(l.lines.map((WoLayoutLine line) => line.end).toList(), <String>['break', 'page', 'break', 'paragraph']);
    expect(l.lines.last.boxes, isEmpty);
    expect(l.lines.last.height, l.lines.first.height);
  });

  test('line spacing', () {
    // Single: win ascent 1854 + external leading 67 (hhea line gap) +
    // descent 434 at 10 pt = 188 + 42.
    WoParagraphLayout l = layout('A', 1000);
    expect((l.lines.single.ascent, l.lines.single.descent, l.lines.single.height), (188, 42, 230));
    expect(l.lines.single.baseline, 188);
    // 1.5 lines: the extra space goes below the text.
    l = layout('A\nA', 1000, format: const WoParagraphFormat(lineSpacing: 360));
    expect(l.lines.map((WoLayoutLine x) => (x.top, x.height, x.baseline)).toList(),
        <(int, int, int)>[(0, 345, 188), (345, 345, 188)]);
    l = layout('A', 1000, format: const WoParagraphFormat(lineSpacing: 300, lineRule: 'exact'));
    // the baseline at 4/5, whatever the font
    expect((l.lines.single.height, l.lines.single.baseline), (300, 240));
    // less than single: ascent and descent shrink in proportion
    l = layout('A', 1000, format: const WoParagraphFormat(lineSpacing: 120));
    expect((l.lines.single.height, l.lines.single.baseline), (115, 94));
    // atLeast: the extra space goes above the text
    l = layout('A', 1000, format: const WoParagraphFormat(lineSpacing: 300, lineRule: 'atLeast'));
    expect((l.lines.single.height, l.lines.single.baseline), (300, 258));
    l = layout('A', 1000, format: const WoParagraphFormat(lineSpacing: 100, lineRule: 'atLeast'));
    expect(l.lines.single.height, 230);
    expect(l.height, 230);
  });

  test('larger text on a line makes it higher', () {
    final WoParagraphLayout l = woLayoutParagraph(
      format: const WoParagraphFormat(),
      runs: <WoLayoutRun>[
        (text: 'A ', format: arial),
        (text: 'A', format: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 40)),
      ],
      markFormat: arial,
      width: 10000,
    );
    // Ascent 1854 + 67 and descent 434 units at 20 pt: 375 + 85.
    expect(l.lines.single.height, 460);
  });

  test('empty paragraph has the height of its mark', () {
    final WoParagraphLayout l = woLayoutParagraph(
      format: const WoParagraphFormat(),
      runs: <WoLayoutRun>[],
      markFormat: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 40),
      width: 1000,
    );
    expect(l.lines.single.boxes, isEmpty);
    expect(l.height, 460);
  });

  test('alignment', () {
    // "AAAA AAAA" = 1124 wide.
    WoParagraphLayout l = layout('AAAA AAAA', 2000, format: const WoParagraphFormat(alignment: 'center'));
    expect(l.lines.single.boxes.first.x, 438);
    l = layout('AAAA AAAA ', 2000, format: const WoParagraphFormat(alignment: 'right'));
    expect(l.lines.single.contentRight, 2000);
    // Justified: all lines but the last reach the right edge.
    l = layout('AAAA AAAA AAAA AAAA AAAA', 2000, format: const WoParagraphFormat(alignment: 'both'));
    expect(l.lines, hasLength(2));
    expect(l.lines.first.contentRight, 2000);
    expect(l.lines.first.boxes[1].width, 56 + 143); // 286 free twips over 2 spaces
    expect(l.lines.last.contentRight, 1124);
    l = layout('AAAA AAAA', 3000, format: const WoParagraphFormat(alignment: 'distribute'));
    expect(l.lines.single.contentRight, 3000);
  });

  test('indents', () {
    final WoParagraphLayout l = layout('AAAA AAAA AAAA', 2400,
        format: const WoParagraphFormat(indentLeft: 400, indentRight: 300, indentFirstLine: 200));
    expect(l.lines.first.boxes.first.x, 600);
    expect(l.lines[1].boxes.first.x, 400);
    for (final WoLayoutLine line in l.lines) {
      expect(line.contentRight, lessThanOrEqualTo(2100));
    }
    // Hanging indent: the first line starts left of the others.
    final WoParagraphLayout h = layout('A\tA', 5000,
        format: const WoParagraphFormat(indentLeft: 720, indentFirstLine: -360));
    expect(h.lines.single.boxes.first.x, 360);
    expect(h.lines.single.boxes.last.x, 720); // the indent acts as a tab stop
  });

  test('default and custom tab stops', () {
    WoParagraphLayout l = layout('A\tA\tA', 5000);
    expect(l.lines.single.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.text).map((WoLayoutBox b) => b.x).toList(),
        <int>[0, 720, 1440]);
    l = layout('A\tA', 5000, format: const WoParagraphFormat(tabs: <WoTabStop>[
      (position: 3000, alignment: 'right', leader: 'none'),
    ]));
    expect(l.lines.single.contentRight, 3000);
    l = layout('A\tAA', 5000, format: const WoParagraphFormat(tabs: <WoTabStop>[
      (position: 3000, alignment: 'center', leader: 'none'),
    ]));
    expect(l.lines.single.boxes.last.x, 3000 - 133);
    l = layout('\t12.5', 5000, run: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20),
        format: const WoParagraphFormat(tabs: <WoTabStop>[
      (position: 3000, alignment: 'decimal', leader: 'none'),
    ]));
    // "12" is 2 * 1139 units = 222 twips at 10 pt.
    expect(l.lines.single.boxes.last.x, 3000 - 222);
  });

  test('capitals, small capitals, hidden text', () {
    WoParagraphLayout l = layout('abc', 5000, run: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20, caps: true));
    expect(words(l.lines.single), <String>['ABC']);
    l = layout('Ab', 5000, run: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20, smallCaps: true));
    expect(l.lines.single.boxes.map((WoLayoutBox b) => (b.text, b.fontSize)).toList(),
        <(String, int)>[('A', 20), ('B', 16)]);
    l = woLayoutParagraph(
      format: const WoParagraphFormat(),
      runs: <WoLayoutRun>[
        (text: 'A', format: arial),
        (text: 'hidden', format: const WoRunFormat(font: 'Arial', fontOther: 'Arial', fontSize: 20, hidden: true)),
        (text: 'B', format: arial),
      ],
      markFormat: arial,
      width: 5000,
    );
    expect(words(l.lines.single), <String>['A', 'B']);
    expect(l.lines.single.boxes.last.start, 7);
  });

  test('fonts without metrics use a free font of the same kind', () {
    expect(woLayoutMetrics(const WoRunFormat(font: 'Aptos', fontKind: 'swiss'), 0x41).family, 'Liberation Sans');
    expect(woLayoutMetrics(const WoRunFormat(font: 'Calibri Light'), 0x41).family, 'Carlito');
    expect(woLayoutMetrics(const WoRunFormat(font: 'Garamond', fontKind: 'roman', bold: true), 0x41).family,
        'Liberation Serif');
    expect(woLayoutMetrics(const WoRunFormat(font: 'Calibri', fontOther: 'Cambria'), 0xE4).family, 'Caladea');
    expect(woLayoutMetrics(const WoRunFormat(font: 'Calibri', fontOther: 'Cambria'), 0x41).family, 'Carlito');
  });

  test('characters a font lacks come from another bundled font', () {
    const WoRunFormat cambria = WoRunFormat(font: 'Cambria', fontOther: 'Cambria', fontSize: 22);
    // Caladea has neither Greek nor Cyrillic
    for (final int c in 'αωΩάжЯ'.runes) {
      for (final bool bold in <bool>[false, true]) {
        final WoFontMetrics m = woLayoutMetrics(WoRunFormat(font: 'Cambria', fontOther: 'Cambria', bold: bold), c);
        expect((m.family, m.bold, m.hasCharacter(c)), ('Liberation Serif', bold, true));
      }
    }
    expect(woLayoutMetrics(cambria, 0xE4).family, 'Caladea');
    expect(woLayoutMetrics(cambria, 0x2011).family, 'Caladea'); // drawn as a hyphen
    // Carlito has Greek, but no combining accents and no prime
    const WoRunFormat calibri = WoRunFormat(font: 'Calibri', fontOther: 'Calibri', fontSize: 22);
    expect(woLayoutMetrics(calibri, 0x3B1).family, 'Carlito');
    expect(woLayoutMetrics(calibri, 0x2032).family, 'Liberation Sans');
    expect(woLayoutMetrics(calibri, 0x301).advanceOf(0x301), 0);
    // symbols that only DejaVu Sans has
    for (final int c in '⇒∈⊂₽☐✓ა'.runes) {
      expect((woLayoutMetrics(cambria, c).family, woLayoutMetrics(cambria, c).hasCharacter(c)), ('DejaVu Sans', true));
    }
    expect(woLayoutMetrics(const WoRunFormat(font: 'Arial', fontOther: 'Arial', bold: true), 0x21D2),
        same(woFallbackMetrics(bold: true)));
    // in no bundled font: a font of the system draws it, in enough room
    for (final WoRunFormat format in <WoRunFormat>[cambria, calibri]) {
      final WoFontMetrics none = woLayoutMetrics(format, 0x4E2D);
      expect(none.advanceOf(0x4E2D) / none.unitsPerEm, greaterThan(0.7));
    }
  });

  test('a letter and its combining accents', () {
    WoParagraphLayout of(String text, WoRunFormat format) => woLayoutParagraph(
          format: const WoParagraphFormat(),
          runs: <WoLayoutRun>[(text: text, format: format)],
          markFormat: format,
          width: 9000,
        );
    for (final String font in <String>['Calibri', 'Cambria', 'Times New Roman', 'Arial']) {
      final WoRunFormat format = WoRunFormat(font: font, fontOther: font, fontSize: 22, characterSpacing: 20);
      final WoLayoutLine apart = of('Cafe\u0301s Mu\u0308ller l\u030Ca', format).lines.single;
      final WoLayoutLine whole = of('Cafés', format).lines.single;
      // one box in the font of the run, as wide as with é
      expect(apart.boxes.first.text, 'Cafe\u0301s');
      expect(apart.boxes.first.length, 6);
      expect(apart.boxes.first.width, whole.boxes.first.width);
      expect(apart.boxes.first.metrics, same(whole.boxes.first.metrics));
      expect(apart.boxes.last.width, of('ľa', format).lines.single.boxes.first.width);
    }
    // no character for both, and Carlito has no accents: both from a font that has them
    const WoRunFormat calibri = WoRunFormat(font: 'Calibri', fontOther: 'Calibri', fontSize: 22);
    final WoLayoutLine other = of('ax\u0301a', calibri).lines.single;
    expect(<String>[for (final WoLayoutBox b in other.boxes) '${b.metrics.family} ${b.text}'],
        <String>['Carlito a', 'Liberation Sans x\u0301', 'Carlito a']);
    expect(other.height, of('a', calibri).lines.single.height);
  });

  test('symbols make a line as high as in Word', () {
    WoLayoutLine of(String text, String font, {String rule = 'auto', int spacing = 240}) => woLayoutParagraph(
          format: WoParagraphFormat(lineRule: rule, lineSpacing: spacing),
          runs: <WoLayoutRun>[(text: text, format: WoRunFormat(font: font, fontOther: font, fontSize: 22))],
          markFormat: const WoRunFormat(),
          width: 9000,
        ).lines.single;
    // what is added above and below the baseline
    (int, int) added(String text, String font) {
      final WoLayoutLine plain = of('S', font);
      final WoLayoutLine line = of('S $text', font);
      return (line.ascent - plain.ascent, line.descent - plain.descent);
    }

    expect(added('✓', 'Calibri'), (28, 0)); // Segoe UI Symbol
    expect(added('☑', 'Calibri'), (11, 10)); // emoji
    expect(added('🚀', 'Arial').$2, 22);
    expect(added('✓🚀', 'Calibri'), (28, 10));
    expect(added('⇒∈ℝ𝔸', 'Calibri'), (0, 0)); // Cambria Math
    expect(added('⇒', 'Courier New').$1, greaterThan(20));
    // the font has them itself
    for (final (String font, String own) in <(String, String)>[
      ('Arial', '♥♪■▲≤→™№'), ('Times New Roman', '♥♪☺'), ('Calibri', '①▪●↔'), ('Cambria', '⌚♠⬆'), ('Aptos', '☐✓'),
    ]) {
      expect(added(own, font), (0, 0), reason: font);
    }
    expect(added('♥', 'Calibri'), (11, 10));
    // fonts of symbols, other scripts
    expect(added('☐', 'MS Gothic'), (0, 0));
    expect(added('გ中', 'Calibri'), (0, 0));
    expect(of('✓', 'Calibri', rule: 'exact', spacing: 300).height, 300);
  });

  test('Aptos has its own height, not that of the font that stands in for it', () {
    WoLayoutLine of(String text, String font, {int size = 200}) {
      final WoRunFormat format = WoRunFormat(font: font, fontOther: font, fontSize: size);
      return woLayoutParagraph(
        format: const WoParagraphFormat(),
        runs: <WoLayoutRun>[if (text.isNotEmpty) (text: text, format: format)],
        markFormat: format,
        width: 9000,
      ).lines.single;
    }

    for (final String text in <String>['Ag', 'ä', '']) {
      expect((of(text, 'Aptos').ascent, of(text, 'Aptos').descent), (1880, 562), reason: text);
    }
    expect(of('Ag', 'Aptos', size: 22).height, 269);
    expect(of('Ag', 'Aptos Display').height, of('Ag', 'Calibri').height + 1); // the same, rounded
    // drawn and measured with the free font
    expect(of('Ag', 'Aptos').boxes.single.metrics.family, 'Liberation Sans');
    expect(of('Ag', 'Aptos').boxes.single.width, of('Ag', 'Arial').boxes.single.width);
  });

  test('of a list label only the ascent counts', () {
    WoLayoutLine of(WoListKind? kind, String text) {
      final WoDocument d = WoDocument.blank();
      if (text.isNotEmpty) d.apply(WoInsertText(d.paragraphs.first, 0, text));
      final WoTextPoint start = (paragraph: d.paragraphs.first, offset: 0);
      if (kind != null) d.apply(WoSetList(start, start, kind));
      final WoParagraph p = d.paragraphs.first;
      const WoRunFormat calibri = WoRunFormat(font: 'Calibri', fontOther: 'Calibri', fontSize: 22);
      final WoListLabel? l = d.listLabel(p);
      return woLayoutParagraph(
        format: const WoParagraphFormat(),
        runs: <WoLayoutRun>[if (text.isNotEmpty) (text: text, format: calibri)],
        markFormat: calibri,
        width: 9000,
        label: l == null
            ? null
            : (text: l.text, level: l.level, numId: l.numId, number: l.number,
                format: const WoRunFormat(font: 'Courier New', fontOther: 'Courier New', fontSize: 60)),
      ).lines.single;
    }

    final WoLayoutLine plain = of(null, 'Item');
    for (final String text in <String>['Item', '']) {
      // the bullet comes from the font Symbol, whatever draws it
      final WoLayoutLine bullet = of(WoListKind.bullet, text);
      expect((bullet.ascent, bullet.descent), (603, plain.descent), reason: text);
      // a number from its own font; its descent (180) does not count
      final WoLayoutLine number = of(WoListKind.number, text);
      expect((number.ascent, number.descent), (500, plain.descent), reason: text);
    }
  });

  test('characters from another font do not change the height of the line', () {
    WoParagraphLayout of(String text, WoRunFormat format) => woLayoutParagraph(
          format: const WoParagraphFormat(),
          runs: <WoLayoutRun>[(text: text, format: format)],
          markFormat: format,
          width: 9000,
        );
    const WoRunFormat cambria = WoRunFormat(font: 'Cambria', fontOther: 'Cambria', fontSize: 22);
    final WoLayoutLine latin = of('delta', cambria).lines.single;
    final WoLayoutLine greek = of('δέλτα', cambria).lines.single;
    expect((greek.height, greek.baseline), (latin.height, latin.baseline));
    expect(greek.boxes.single.metrics.family, 'Liberation Serif');
    final WoFontMetrics serif = woFontMetrics('Times New Roman')!;
    expect(greek.boxes.single.width, serif.unitsToTwips(serif.widthOf('δέλτα'), 22));
    // Latin and Greek in one word: two boxes next to each other
    final List<WoLayoutBox> mixed = of('5μm', cambria).lines.single.boxes;
    expect(<String>[for (final WoLayoutBox b in mixed) '${b.metrics.family} ${b.text}'],
        <String>['Caladea 5', 'Liberation Serif μ', 'Caladea m']);
    expect(mixed[2].x, mixed[1].x + mixed[1].width);
  });

  test('describe; a tab whose stop is beyond the right edge starts a new line', () {
    expect(layout('AAAA AA\tA', 1000).describe(),
        '0 230 188 wrap | 0:AAAA 534:_56 590:AA\n'
        '230 230 188 paragraph | 0:\\t720 720:A\n');
  });
}
