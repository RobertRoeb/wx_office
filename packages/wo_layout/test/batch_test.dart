@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import '../tool/batch.dart';

// The comparison of the batch test (tool/batch.dart), without Word.
void main() {
  test('the same lines, in other characters for ligatures and bullets', () {
    final Map<String, Object?> r = compareLines(
      <VisualLine>[(page: 1, text: '• offer first'), (page: 2, text: 'end')],
      <VisualLine>[(page: 1, text: '\uf0b7 o\ufb00er \ufb01rst'), (page: 2, text: 'end')],
    );
    expect(r['lines'], 1.0);
    expect(r['words'], 1.0);
    expect(r['extraLines'], 0);
    expect(r['firstDifference'], isNull);
  });

  test('another line break and another page', () {
    final Map<String, Object?> r = compareLines(
      <VisualLine>[(page: 1, text: 'one two'), (page: 1, text: 'three four'), (page: 1, text: 'five')],
      <VisualLine>[(page: 1, text: 'one two three'), (page: 1, text: 'four'), (page: 2, text: 'five')],
      withText: true,
    );
    expect(r['lines'], 0.0);
    expect(r['words'], 4 / 5);
    expect(r['extraLines'], 3);
    expect(r['firstDifference'], 1);
    expect(r['missingLines'], hasLength(3));
  });

  test('a line that occurs twice is needed twice', () {
    final Map<String, Object?> r = compareLines(
      <VisualLine>[(page: 1, text: 'same')],
      <VisualLine>[(page: 1, text: 'same'), (page: 1, text: 'same')],
    );
    expect(r['lines'], 0.5);
  });

  test('cells of a row are one line; features', () {
    final WoDocument document = WoDocument.read(File('../../test/corpus/Doc_05.docx').readAsBytesSync());
    final WoDocumentLayout layout = woLayoutDocument(document);
    final int placed = layout.pages.single.lines.length;
    expect(visualLines(layout).length, lessThan(placed));
    expect(featuresOf(document.package), <String>['tables']);
  });
}
