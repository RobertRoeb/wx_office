// Edits on every paragraph of the corpus: insert, split, merge, delete,
// then undo everything.

@TestOn('vm')
library;

import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

String bodyXml(WoDocument d) =>
    d.package.xmlOf(d.mainPart).rootElement.childElements.singleWhere((XmlElement e) => e.name.local == 'body' && e.name.namespaceUri == _w).toXmlString();

List<File> corpus() => <File>[
      for (final FileSystemEntity e in Directory('../../test/corpus').listSync(recursive: true))
        if (e is File && e.path.endsWith('.docx')) e,
    ]..sort((File a, File b) => a.path.compareTo(b.path));

void main() {
  for (final File file in corpus()) {
    test('edit and undo every paragraph of ${file.path.split('/').last}', () {
      final WoDocument d = WoDocument.read(file.readAsBytesSync(), random: Random(7));
      final String original = bodyXml(d);
      final List<String> texts = <String>[for (final WoParagraph p in d.body.paragraphs) p.text];
      final List<WoChange> changes = <WoChange>[];
      int edited = 0;
      for (final WoParagraph p in d.body.paragraphs.toList()) {
        final String text = p.text;
        // a point that is not inside a surrogate pair
        int middle = text.length ~/ 2;
        if (middle > 0 && middle < text.length && text.codeUnitAt(middle) >= 0xDC00 && text.codeUnitAt(middle) <= 0xDFFF) {
          middle--;
        }
        // insert, split there, merge again, delete the insertion
        WoChange c = d.apply(WoInsertText(p, middle, 'X\tY'));
        changes.add(c);
        expect(c.caret.paragraph.text, '${text.substring(0, middle)}X\tY${text.substring(middle)}');
        c = d.apply(WoSplitParagraph(c.caret.paragraph, middle + 1));
        changes.add(c);
        final List<WoParagraph> two = c.paragraphs;
        expect(two.map((WoParagraph q) => q.text).join('|'),
            '${text.substring(0, middle)}X|\tY${text.substring(middle)}');
        c = d.apply(WoDeleteText((paragraph: two[0], offset: middle + 1), (paragraph: two[1], offset: 0)));
        changes.add(c);
        c = d.apply(WoDeleteText((paragraph: c.caret.paragraph, offset: middle), (paragraph: c.caret.paragraph, offset: middle + 3)));
        changes.add(c);
        expect(c.caret.paragraph.text, text);
        edited++;
      }
      expect(edited, texts.length);
      for (final WoChange c in changes.reversed) {
        c.undo();
      }
      expect(bodyXml(d), original);
      for (final WoChange c in changes) {
        c.redo();
      }
      expect(<String>[for (final WoParagraph p in d.body.paragraphs) p.text], texts);
      // saving (which gives missing paragraph ids) and reading again keeps
      // the text
      final WoDocument saved = WoDocument.read(d.save());
      expect(<String>[for (final WoParagraph p in saved.body.paragraphs) p.text], texts);
    });

    test('format all of ${file.path.split('/').last} and undo', () {
      final WoDocument d = WoDocument.read(file.readAsBytesSync(), random: Random(7));
      final String original = bodyXml(d);
      final List<WoParagraph> top = <WoParagraph>[for (final WoBlock b in d.body.blocks) if (b is WoParagraph) b];
      final List<String> texts = <String>[for (final WoParagraph p in d.body.paragraphs) p.text];
      final List<WoChange> changes = <WoChange>[];
      // everything, then a part of every paragraph
      changes.add(d.apply(WoFormatText((paragraph: top.first, offset: 0), (paragraph: top.last, offset: top.last.text.length),
          const WoCharacterFormat(bold: true, font: 'Carlito', fontSize: 22, color: 'C00000'))));
      for (final WoParagraph p in d.body.paragraphs.toList()) {
        final int length = p.text.length;
        int a = length ~/ 3, b = 2 * length ~/ 3;
        // not inside a surrogate pair
        if (a > 0 && a < length && p.text.codeUnitAt(a) >= 0xDC00 && p.text.codeUnitAt(a) <= 0xDFFF) a--;
        if (b > 0 && b < length && p.text.codeUnitAt(b) >= 0xDC00 && p.text.codeUnitAt(b) <= 0xDFFF) b--;
        changes.add(d.apply(WoFormatText((paragraph: p, offset: a), (paragraph: p, offset: b),
            const WoCharacterFormat(bold: false, italic: true, highlight: 'yellow', verticalAlign: 'superscript'))));
      }
      // paragraph formatting of everything (the paragraphs are new nodes now)
      final List<WoParagraph> now = <WoParagraph>[for (final WoBlock b in d.body.blocks) if (b is WoParagraph) b];
      changes.add(d.apply(WoFormatParagraphs((paragraph: now.first, offset: 0),
          (paragraph: now.last, offset: now.last.text.length),
          const WoParagraphSettings(alignment: 'center', indentSteps: 1, spaceAfter: 120, lineSpacing: 300, shading: 'FFF2CC'))));
      // (what comes before the first paragraph, a table, is not in the range)
      for (final WoBlock b in d.body.blocks.skipWhile((WoBlock b) => b is! WoParagraph)) {
        if (b is WoParagraph) expect(d.formats.paragraphFormat(b).shading, 'FFF2CC');
      }
      expect(<String>[for (final WoParagraph p in d.body.paragraphs) p.text], texts);
      for (final WoChange c in changes.reversed) {
        c.undo();
      }
      expect(bodyXml(d), original);
      // done again, saved (which adds paragraph ids) and read again
      for (final WoChange c in changes) {
        c.redo();
      }
      final WoDocument saved = WoDocument.read(d.save());
      expect(<String>[for (final WoParagraph p in saved.body.paragraphs) p.text], texts);
      // the range began with the first paragraph of the body itself
      // (some files have only tables)
      for (final WoParagraph p in saved.body.blocks.whereType<WoParagraph>().where((WoParagraph p) => p.text.isNotEmpty).take(1)) {
        expect(p.runs.where((WoRun r) => r.text.isNotEmpty).first.properties.font, 'Carlito');
      }
    });
  }
}
