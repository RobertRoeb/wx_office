// Creating, linking and removing headers and footers, page number fields.

import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

String xmlOf(WoDocument document, String part) => document.package.xmlOf(part).toXmlString();

// Every part that text or settings can be in (without the declarations of
// namespaces on their roots, which stay).
String state(WoDocument d) => <String>[
      for (final String part in <String>[d.mainPart, 'word/header1.xml', 'word/footer1.xml', 'word/settings.xml'])
        if (d.package.hasPart(part)) ...d.package.xmlOf(part).rootElement.children.map((n) => n.toXmlString()),
    ].join('\n');

WoTextPoint start(WoDocument d) => (paragraph: d.paragraphs.first, offset: 0);

// The text with fields as {instruction:result}.
String shown(WoParagraph p) {
  String text = p.text;
  for (final WoField f in p.fields.reversed) {
    text = text.replaceRange(f.begin, f.end, '{${f.instruction}:${text.substring(f.start, f.end)}}');
  }
  return text;
}

void main() {
  group('headers and footers', () {
    test('a new header', () {
      final WoDocument d = WoDocument.blank();
      final WoHistory history = WoHistory(d);
      final WoChange change = history.apply(WoInsertHeaderFooter(0, caret: start(d)));
      expect(d.sections.first.properties.headerParts, <String, String>{'default': 'word/header1.xml'});
      expect(d.partOf(change.caret.paragraph), 'word/header1.xml');
      expect(d.formats.paragraphStyleName(change.caret.paragraph), 'header');
      history.apply(WoInsertText(change.caret.paragraph, 0, 'Report'));
      final WoChange split = history.apply(WoSplitParagraph(d.headerFooter('word/header1.xml')!.paragraphs.first, 6));
      history.apply(WoInsertTable(split.caret.paragraph, 0, rows: 1, columns: 2));

      // saved and read again
      final WoDocument read = WoDocument.read(d.save());
      final WoHeaderFooter header = read.headerFooter(read.sections.first.properties.headerParts['default']!)!;
      expect(header.paragraphs.first.text, 'Report');
      expect(header.blocks.whereType<WoTable>(), hasLength(1));
      expect(xmlOf(read, header.part), contains('w14:paraId'));
      expect(utf8.decode(read.package.bytesOf('[Content_Types].xml')!), contains('/word/header1.xml'));

      // undone: no header, and the caret in the body again
      WoTextSelection? selection;
      while (history.canUndo) {
        selection = history.undo();
      }
      expect(d.sections.first.properties.headerParts, isEmpty);
      expect(selection!.caret, start(d));
      while (history.canRedo) {
        history.redo();
      }
      expect(d.headerFooter('word/header1.xml')!.paragraphs.first.text, 'Report');
      expect(() => d.apply(WoInsertHeaderFooter(0, caret: start(d))), throwsA(isA<WoDocxException>()));
    });

    test('sections: a copy of the one before, and linked again', () {
      final WoDocument d = WoDocument.blank();
      final WoHistory history = WoHistory(d);
      history.apply(WoInsertText(d.paragraphs.first, 0, 'ab'));
      history.apply(WoInsertBreak.section(d.paragraphs.first, 1));
      final WoTextPoint header = history.apply(WoInsertHeaderFooter(0, footer: true, caret: start(d))).caret;
      history.apply(WoInsertText(header.paragraph, 0, 'One'));
      final WoTextPoint second = history.apply(WoInsertHeaderFooter(1, footer: true, caret: start(d))).caret;
      expect(second.paragraph.text, 'One');
      history.apply(WoInsertText(second.paragraph, 3, ' and two'));
      expect(<String?>[for (final WoSection s in d.sections) s.properties.footerParts['default']],
          <String>['word/footer1.xml', 'word/footer2.xml']);
      expect(d.headerFooter('word/footer1.xml')!.paragraphs.single.text, 'One');
      expect(d.headerFooter('word/footer2.xml')!.paragraphs.single.text, 'One and two');
      final WoTextPoint first = (paragraph: d.headerFooter('word/footer1.xml')!.paragraphs.first, offset: 0);
      final WoTextPoint inSecond = (paragraph: d.headerFooter('word/footer2.xml')!.paragraphs.first, offset: 1);
      final WoChange link = history.apply(WoLinkHeaderFooter(1, footer: true, caret: inSecond, caretAfter: first));
      expect(d.sections.last.properties.footerParts, isEmpty);
      expect(link.caret, first);
      expect(history.undo()!.caret, inSecond);
      expect(d.sections.last.properties.footerParts, hasLength(1));
    });

    test('removing the content', () {
      final WoDocument d = WoDocument.blank();
      final WoHistory history = WoHistory(d);
      final WoTextPoint at = history.apply(WoInsertHeaderFooter(0, caret: start(d))).caret;
      history.apply(WoInsertText(at.paragraph, 0, 'x'));
      history.apply(WoSplitParagraph(d.headerFooter('word/header1.xml')!.paragraphs.first, 1));
      final String before = xmlOf(d, 'word/header1.xml');
      expect(d.apply(WoClearHeaderFooter('word/header1.xml', caret: start(d))).caret, start(d));
      final WoHeaderFooter header = d.headerFooter('word/header1.xml')!;
      expect(header.paragraphs.single.text, '');
      expect(d.formats.paragraphStyleName(header.paragraphs.single), 'header');
      expect(before, isNot(xmlOf(d, 'word/header1.xml')));
    });

    test('first page, even pages, distances', () {
      for (final WoDocument d in <WoDocument>[WoDocument.blank(), WoDocument.blank(bare: true)]) {
        final WoHistory history = WoHistory(d);
        history.apply(WoSetPageSetup(0, const WoPageSetup(titlePage: true, headerDistance: 500, footerDistance: 600),
            caret: start(d)));
        final WoSectionProperties s = d.sections.first.properties;
        expect((s.titlePage, s.headerDistance, s.footerDistance), (true, 500, 600));
        expect(d.formats.evenAndOddHeaders, isFalse);
        history.apply(WoSetEvenAndOddHeaders(true, caret: start(d)));
        expect(d.formats.evenAndOddHeaders, isTrue);
        final WoDocument read = WoDocument.read(d.save());
        expect(read.formats.evenAndOddHeaders, isTrue);
        history.undo();
        expect(d.formats.evenAndOddHeaders, isFalse);
        history.redo();
        history.apply(WoSetEvenAndOddHeaders(false, caret: start(d)));
        expect(d.formats.evenAndOddHeaders, isFalse);
        history.undo();
        expect(d.formats.evenAndOddHeaders, isTrue);
        history.apply(WoSetPageSetup(0, const WoPageSetup(titlePage: false), caret: start(d)));
        expect(d.sections.first.properties.titlePage, isFalse);
      }
    });
  });

  group('page number fields', () {
    late WoDocument d;
    WoParagraph p() => d.paragraphs.first;
    setUp(() {
      d = WoDocument.blank();
      d.apply(WoInsertText(p(), 0, 'ab'));
      d.apply(WoInsertField(p(), 1, 'PAGE', result: '12'));
      expect(shown(p()), 'a{PAGE:12}b');
    });

    test('text beside a field stays outside', () {
      d.apply(WoInsertText(p(), 3, 'X'));
      d.apply(WoInsertText(p(), 4, 'Y'));
      d.apply(WoInsertText(p(), 1, 'W'));
      expect(shown(p()), 'aW{PAGE:12}XYb');
      d.apply(WoDeleteText((paragraph: p(), offset: 0), (paragraph: p(), offset: 2)));
      d.apply(WoInsertText(p(), 0, 'V'));
      expect(shown(p()), 'V{PAGE:12}XYb');
    });

    test('at the start, in the only text, twice', () {
      d = WoDocument.blank();
      d.apply(WoInsertField(p(), 0, 'PAGE'));
      d.apply(WoInsertField(p(), 1, 'NUMPAGES'));
      d.apply(WoInsertText(p(), 1, '/'));
      expect(shown(p()), '{PAGE:1}/{NUMPAGES:1}');
      d.apply(WoInsertText(p(), 0, '('));
      d.apply(WoInsertText(p(), 4, ')'));
      expect(shown(p()), '({PAGE:1}/{NUMPAGES:1})');
    });

    test('deleted with its result', () {
      final WoChange change = d.apply(WoDeleteText((paragraph: p(), offset: 1), (paragraph: p(), offset: 3)));
      expect(shown(p()), 'ab');
      expect(p().fields, isEmpty);
      change.undo();
      expect(shown(p()), 'a{PAGE:12}b');
    });

    test('split before and after it', () {
      final WoChange change = d.apply(WoSplitParagraph(p(), 1));
      expect(<String>[for (final WoParagraph q in d.paragraphs) shown(q)], <String>['a', '{PAGE:12}b']);
      change.undo();
      d.apply(WoSplitParagraph(p(), 3));
      expect(<String>[for (final WoParagraph q in d.paragraphs) shown(q)], <String>['a{PAGE:12}', 'b']);
    });

    test('formatting reaches the next result', () {
      d.apply(WoFormatText((paragraph: p(), offset: 0), (paragraph: p(), offset: 3), const WoCharacterFormat(bold: true)));
      expect(p().fields.single.formatRun!.properties.bold, isTrue);
    });

    test('copied', () {
      final WoFragment f = d.copyFragment((paragraph: p(), offset: 1), (paragraph: p(), offset: 4));
      d.apply(WoInsertFragment(p(), 4, WoFragment.fromXml(f.toXml())));
      expect(shown(p()), 'a{PAGE:12}b{PAGE:12}b');
    });
  });

  test('random edits around fields, undone and done again', () {
    for (int seed = 0; seed < 150; seed++) {
      final Random random = Random(seed);
      final WoDocument d = WoDocument.blank();
      final WoHistory history = WoHistory(d);
      history.apply(WoInsertHeaderFooter(0, caret: start(d)));
      final WoHeaderFooter header = d.headerFooter('word/header1.xml')!;
      final List<String> states = <String>[state(d)];
      for (int step = 0; step < 25; step++) {
        final List<WoParagraph> all = header.paragraphs.toList();
        final int index = random.nextInt(all.length);
        final WoParagraph p = all[index];
        // places outside of fields, as the caret has them
        final List<int> places = <int>[
          for (int i = 0; i <= p.text.length; i++)
            if (!p.fields.any((WoField f) => f.begin < i && i < f.end)) i,
        ];
        final int a = places[random.nextInt(places.length)];
        final int b = places[random.nextInt(places.length)];
        final String text = header.paragraphs.map(shown).join('\n');
        final int before = <int>[for (final WoParagraph q in all.take(index)) shown(q).length + 1].fold(0, (int x, int y) => x + y);
        int at(int offset) => before +
            offset +
            <int>[for (final WoField f in p.fields) if (f.end <= offset) f.instruction.length + 3].fold(0, (int x, int y) => x + y);
        final String expected;
        switch (random.nextInt(5)) {
          case 0 || 1:
            history.apply(WoInsertText(p, a, 'x$step'));
            expected = text.replaceRange(at(a), at(a), 'x$step');
          case 2:
            history.apply(WoInsertField(p, a, 'PAGE', result: '${random.nextInt(200)}'));
            expected = header.paragraphs.map(shown).join('\n');
            expect(header.paragraphs.elementAt(index).fields.length, p.fields.length + 1);
          case 3:
            history.apply(WoSplitParagraph(p, a));
            expected = text.replaceRange(at(a), at(a), '\n');
          default:
            history.apply(WoDeleteText((paragraph: p, offset: a), (paragraph: p, offset: b)));
            expected = text.replaceRange(at(min(a, b)), at(max(a, b)), '');
        }
        expect(header.paragraphs.map(shown).join('\n'), expected, reason: 'seed $seed step $step');
        states.add(state(d));
      }
      for (int i = states.length - 2; i >= 0; i--) {
        history.undo();
        expect(state(d), states[i], reason: 'seed $seed undo to $i');
      }
      for (int i = 1; i < states.length; i++) {
        history.redo();
      }
      expect(state(d), states.last);
    }
  });
}
