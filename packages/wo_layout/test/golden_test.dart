import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'golden/corpus.g.dart';

// The layout of every corpus document equals its golden layout, in the VM
// and compiled to JavaScript. After a deliberate change of the layout run
// `dart run tool/golden.dart` and check the diff of test/golden/*.txt.
void main() {
  for (final MapEntry<String, (String, String)> e in goldenCorpus.entries) {
    test(e.key, () {
      final WoDocument document = WoDocument.read(base64.decode(e.value.$1));
      expect(woLayoutDocument(document).describe(boxes: true), e.value.$2);
    });
  }
}
