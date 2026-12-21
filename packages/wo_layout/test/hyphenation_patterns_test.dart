@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_hyphen/wo_hyphen.dart';
import 'package:wo_layout/wo_layout.dart';

// German text with the real patterns: every hyphen is at a place the
// patterns allow, and the text needs no more lines than without.
void main() {
  test('German paragraph', () {
    final WoHyphenator german = WoHyphenator.parse(File('../wo_hyphen/data/hyph-de-1996.woh').readAsStringSync());
    final WoHyphenation hyphenation = WoHyphenation(
      hyphenatorFor: (String language) => woHyphenationPatternsFor(language) == 'de-1996' ? german : null,
    );
    const WoRunFormat format = WoRunFormat(font: 'Calibri', fontOther: 'Calibri', fontSize: 22, language: 'de-DE');
    const String text = 'Die Silbentrennung verbessert den Blocksatz erheblich, besonders bei schmalen '
        'Spalten mit langen zusammengesetzten Wörtern wie Donaudampfschifffahrtsgesellschaft '
        'oder Textverarbeitungsprogramm und Rechtschreibprüfung.';
    WoParagraphLayout layout(WoHyphenation? h) => woLayoutParagraph(
          format: const WoParagraphFormat(alignment: 'both'),
          runs: <WoLayoutRun>[(text: text, format: format)],
          markFormat: format,
          width: 2600,
          hyphenation: h,
        );
    final WoParagraphLayout plain = layout(null);
    final WoParagraphLayout hyphenated = layout(hyphenation);
    expect(hyphenated.lines.length, lessThanOrEqualTo(plain.lines.length));
    int hyphens = 0;
    for (final WoLayoutLine line in hyphenated.lines) {
      expect(line.contentRight, lessThanOrEqualTo(2600));
      final WoLayoutBox last = line.boxes.lastWhere((WoLayoutBox b) => b.kind != WoBoxKind.space);
      if (last.kind != WoBoxKind.hyphen) continue;
      hyphens++;
      // The word around the hyphen, and the place inside it.
      final int at = last.start;
      int start = at;
      while (start > 0 && RegExp(r'\p{L}', unicode: true).hasMatch(text[start - 1])) {
        start--;
      }
      int end = at;
      while (end < text.length && RegExp(r'\p{L}', unicode: true).hasMatch(text[end])) {
        end++;
      }
      expect(german.positions(text.substring(start, end)), contains(at - start), reason: text.substring(start, end));
    }
    expect(hyphens, greaterThan(0));
  });
}
