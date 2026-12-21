@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../tool/golden.dart' as tool;
import 'golden/corpus.g.dart';

// corpus.g.dart and the golden text files belong to the current corpus.
void main() {
  test('golden files are up to date with the corpus', () {
    final Map<String, List<int>> files = tool.corpusFiles();
    expect(goldenCorpus.keys.toList(), files.keys.toList(),
        reason: 'corpus changed: run dart run tool/golden.dart');
    for (final String name in files.keys) {
      expect(base64.decode(goldenCorpus[name]!.$1), files[name], reason: '$name changed');
      expect(File('test/golden/${tool.goldenName(name)}').readAsStringSync(), goldenCorpus[name]!.$2, reason: name);
    }
  });
}
