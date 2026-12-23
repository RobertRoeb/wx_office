// Tables of contents in the documents of the corpus: update those there,
// insert one more, remove it, undo everything.

@TestOn('vm')
library;

import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

void main() {
  final List<File> files = <File>[
    for (final FileSystemEntity e in Directory('../../test/corpus').listSync(recursive: true))
      if (e is File && e.path.endsWith('.docx')) e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  for (final File file in files) {
    test('tables of contents in ${file.path.split('/').last}', () {
      final WoDocument d = WoDocument.read(file.readAsBytesSync(), random: Random(7));
      String xml() => d.package.xmlOf(d.mainPart).toXmlString();
      final String original = xml();
      final List<WoChange> changes = <WoChange>[];
      final int count = d.tablesOfContents.length;
      for (int i = 0; i < count; i++) {
        final WoTableOfContents t = d.tablesOfContents[i];
        final List<String> before = <String>[for (final WoParagraph p in t.paragraphs) p.text];
        if (t.options.isSupported) changes.add(d.apply(WoUpdateTableOfContents(t)));
        changes.add(d.apply(WoUpdateTocPageNumbers(d.tablesOfContents[i], (WoTextPoint h) => '7')));
        // ignore: avoid_print
        print('${t.instruction}: ${before.length} -> ${d.tablesOfContents[i].paragraphs.length} paragraphs');
      }
      final WoParagraph last = d.paragraphs.last;
      if (d.tableOfContentsAt(last) == null) {
        changes.add(d.apply(WoInsertTableOfContents(last, last.text.length, instruction: WoTocOptions.instruction())));
        expect(d.tablesOfContents.length, count + 1);
        changes.add(d.apply(WoRemoveTableOfContents(d.tableOfContentsAt(changes.last.caret.paragraph)!)));
      }
      expect(d.tablesOfContents.length, count);
      final String after = xml();
      for (final WoChange c in changes.reversed) {
        c.undo();
      }
      expect(xml(), original);
      for (final WoChange c in changes) {
        c.redo();
      }
      expect(xml(), after);
    });
  }
}
