// Replacing text in the documents of the corpus, and undoing it.

@TestOn('vm')
library;

import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

import 'search_test.dart' show replaceAll;

void main() {
  final List<File> files = <File>[
    for (final FileSystemEntity e in Directory('../../test/corpus').listSync(recursive: true))
      if (e is File && e.path.endsWith('.docx')) e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  for (final File file in files) {
    test('replace all in ${file.path.split('/').last}', () {
      final WoDocument d = WoDocument.read(file.readAsBytesSync(), random: Random(7));
      String xml() => d.package.xmlOf(d.mainPart).toXmlString();
      final String original = xml();
      final WoHistory history = WoHistory(d);
      final List<String> before = <String>[for (final WoParagraph p in d.paragraphs) p.text];
      final int count = replaceAll(history, WoSearch('e', matchCase: true), '<>');
      expect(d.find(WoSearch('<>')), hasLength(greaterThanOrEqualTo(count)));
      if (count > 0) {
        history.undo();
        expect(<String>[for (final WoParagraph p in d.paragraphs) p.text], before);
        expect(xml(), original);
      }
    });
  }
}
