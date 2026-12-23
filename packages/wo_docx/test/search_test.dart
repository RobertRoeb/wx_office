// Finding and replacing text. The expected matches are those of Word (find
// and replace all with `#`, measured 2026-12-23).

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

import 'toc_test.dart' show doc;

String r(String text, [String properties = '']) =>
    '<w:r>${properties.isEmpty ? '' : '<w:rPr>$properties</w:rPr>'}<w:t xml:space="preserve">$text</w:t></w:r>';
String p(String runs) => '<w:p>$runs</w:p>';

/// [text] with every match replaced by `#`.
String mark(String find, String text, {bool matchCase = false, bool wholeWords = false}) {
  String result = text;
  for (final ({int start, int end}) m
      in WoSearch(find, matchCase: matchCase, wholeWords: wholeWords).matchesIn(text).reversed) {
    result = result.replaceRange(m.start, m.end, '#');
  }
  return result;
}

List<String> texts(WoDocument document) => <String>[for (final WoParagraph p in document.paragraphs) p.text];

int replaceAll(WoHistory history, WoSearch search, String replacement) {
  final List<WoTextMatch> matches = history.document.find(search);
  history.transact('Replace all', () {
    WoParagraph? before;
    WoParagraph? now;
    for (final WoTextMatch m in matches.reversed) {
      now = m.paragraph == before ? now : m.paragraph;
      before = m.paragraph;
      now = history.replaceMatch(search, (paragraph: now!, start: m.start, end: m.end), replacement).paragraph;
    }
  });
  return matches.length;
}

void main() {
  test('what counts as the same', () {
    expect(mark('coop', 'co\u00ADop Coop c\u00ADoo\u00ADp\u00AD'), '# # #\u00AD');
    expect(mark('a b', 'a\u00A0b a b'), '# #');
    expect(mark('a\u00A0b', 'a\u00A0b a b'), '# a b');
    expect(mark('"xq"', '\u201Cxq\u201D "xq" \u201Exq\u201C'), '# # #');
    expect(mark('\u201Cxq\u201D', '\u201Cxq\u201D "xq" \u201Exq\u201C'), '# "xq" \u201Exq\u201C');
    expect(mark("'yq", "\u2019yq 'yq"), '# #');
    expect(mark('\u2019yq', "\u2019yq 'yq"), "# 'yq");
    expect(mark('e-f', 'e\u2011f e-f e\u2013f'), '# # e\u2013f');
    expect(mark('strasse', 'stra\u00DFe STRASSE'), 'stra\u00DFe #');
    expect(mark('\u00E9t', '\u00C9t \u00E9t et'), '# # et');
    expect(mark('et', '\u00C9t \u00E9t et'), '\u00C9t \u00E9t #');
    expect(mark('\u00E4h', '\u00C4h \u00E4h ah'), '# # ah');
    expect(mark('line brk', 'line\nbrk line brk line\tbrk'), 'line\nbrk # line\tbrk');
    expect(mark('aa', 'aaaaa'), '##a');
    expect(mark('', 'abc'), 'abc');
    // a letter that gets longer as a small one keeps the places right
    expect(mark('b', '\u0130aB'), '\u0130a#');
  });

  test('match case, whole words', () {
    expect(mark('hello', 'Hello HELLO hello', matchCase: true), 'Hello HELLO #');
    expect(
        mark('cat', "cat cats con_cat cat-fish cat's 2cat cat. (cat)cat2 \u00E4cat cat\u00E4 l'cat catcat", wholeWords: true),
        "# cats con_# #-fish #'s 2cat #. (#)cat2 \u00E4cat cat\u00E4 l'# catcat");
    expect(mark("cat's", "cat's cat", wholeWords: true), '# cat');
  });

  test('capitals of the replacement', () {
    String all(String find, String replacement, String text, {bool matchCase = false}) => <String>[
          for (final String word in text.split(' '))
            mark(find, word, matchCase: matchCase) == '#'
                ? WoSearch(find, matchCase: matchCase).replacementFor(word, replacement)
                : word,
        ].join(' ');
    expect(all('hello', 'world', 'Hello HELLO hello hELLo HeLLo'), 'World WORLD world world World');
    expect(all('jello', 'mcDonald', 'Jello JELLO jello'), 'McDonald MCDONALD mcDonald');
    expect(all('JELLO', 'World', 'Jello JELLO jello'), 'World WORLD World');
    expect(all('jello', 'world', 'Jello JELLO jello', matchCase: true), 'Jello JELLO world');
    expect(all('k', 'word', 'K k'), 'WORD word');
    expect(all('l1l', 'word', 'L1L L1l'), 'WORD Word');
    expect(all('12', 'word', '12'), 'word');
  });

  test('hidden text is not found', () {
    final WoDocument document = doc('${p(r('hid') + r('dd', '<w:vanish/>') + r('en'))}'
        '${p(r('hidden') + r('hidden', '<w:vanish/>') + r(' hidden'))}');
    expect(document.find(WoSearch('hidden')).map((WoTextMatch m) => (m.start, m.end)), <(int, int)>[(0, 6), (13, 19)]);
    expect(document.find(WoSearch('hiddden')), isEmpty);
  });

  test('replace all: the formatting of the first character, tables, undo', () {
    final WoDocument document = doc('${p(r('pp', '<w:b/>') + r('qq rr') + r('pp') + r('qq', '<w:b/>'))}'
        '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid><w:tr><w:tc><w:tcPr/>${p(r('a PPQQ'))}</w:tc></w:tr></w:tbl>'
        '${p('<w:hyperlink w:anchor="x">${r('ppqq')}</w:hyperlink>')}');
    final List<String> before = texts(document);
    final WoHistory history = WoHistory(document);
    expect(replaceAll(history, WoSearch('ppqq'), 'new'), 4);
    expect(texts(document).take(3), <String>['new rrnew', 'a NEW', 'new']);
    final List<WoRun> runs = document.paragraphs.first.runs.where((WoRun r) => r.text.isNotEmpty).toList();
    expect(runs.map((WoRun r) => (r.text, r.properties.bold ?? false)), <(String, bool)>[('new', true), (' rr', false), ('new', false)]);
    expect(document.paragraphs.elementAt(2).inlines.single, isA<WoHyperlink>());
    history.undo();
    expect(texts(document), before);
    expect(history.canUndo, isFalse);
    // by nothing
    replaceAll(history, WoSearch('ppqq'), '');
    expect(texts(document).take(3), <String>[' rr', 'a ', '']);
    // a replacement that has the text again is not searched again; a pair of
    // code units is one character
    history.undo();
    expect(replaceAll(history, WoSearch('q'), '\u{1F600}q'), 8);
    expect(texts(document).first, 'pp\u{1F600}q\u{1F600}q rrpp\u{1F600}q\u{1F600}q');
    expect(replaceAll(history, WoSearch('\u{1F600}'), 'x'), 8);
    expect(texts(document).first, 'ppxqxq rrppxqxq');
  });
}
