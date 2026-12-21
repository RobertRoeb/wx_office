@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

// WoLayoutJob in small steps gives the layout of woLayoutDocument.
void main() {
  final List<File> files = Directory('../../test/corpus')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.docx'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  for (final File file in files) {
    test(file.path.substring(file.path.indexOf('corpus/') + 7), () {
      final WoDocument document = WoDocument.read(file.readAsBytesSync());
      final String expected = woLayoutDocument(document).describe(boxes: true);
      final WoLayoutJob job = WoLayoutJob(document);
      expect(job.isDone, isFalse);
      expect(job.pages, isEmpty);
      int steps = 0;
      while (!job.step(1)) {
        steps++;
        expect(job.pages, isNotEmpty);
      }
      expect(steps, greaterThan(0));
      expect(job.isDone, isTrue);
      expect(job.step(1), isTrue);
      expect(job.layout.describe(boxes: true), expected);
    });
  }

  // After edits, a job that reuses the layouts of the job before gives the
  // layout of a new one; undo too.
  for (final File file in files) {
    test('reuse after edits: ${file.path.substring(file.path.indexOf('corpus/') + 7)}', () {
      final WoDocument document = WoDocument.read(file.readAsBytesSync());
      WoLayoutJob done(WoLayoutJob job) {
        while (!job.step(1 << 30)) {}
        return job;
      }

      WoLayoutJob job = done(WoLayoutJob(document));
      final WoHistory history = WoHistory(document);
      final List<WoParagraph> paragraphs = document.paragraphs.toList();
      // every third paragraph (also in table cells): insert text and split
      // the paragraph there
      for (int i = 0; i < paragraphs.length; i += 3) {
        final WoParagraph p = paragraphs[i];
        final int middle = p.text.length ~/ 2;
        final WoChange insert = history.apply(WoInsertText(p, middle, 'abc def ghi '));
        final WoChange split = history.apply(WoSplitParagraph(insert.caret.paragraph, insert.caret.offset));
        final String expected = woLayoutDocument(document).describe(boxes: true);
        job = done(WoLayoutJob(document, reuse: job));
        expect(job.layout.describe(boxes: true), expected);
        expect(split.paragraphs, hasLength(2));
      }
      while (history.canUndo) {
        history.undo();
        final String expected = woLayoutDocument(document).describe(boxes: true);
        job = done(WoLayoutJob(document, reuse: job));
        expect(job.layout.describe(boxes: true), expected);
      }
    });
  }
}
