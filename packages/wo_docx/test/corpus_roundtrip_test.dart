@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';

import '../bin/roundtrip.dart';

// Every .docx file of test/corpus and its subdirectories through the
// modes of the round trip tool (only in the VM: the browser cannot read
// files).
void main() {
  final List<File> files = Directory('../../test/corpus')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.docx'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  test('corpus found, also the files written by LibreOffice', () {
    expect(files.length, greaterThanOrEqualTo(10));
    expect(files.any((File f) => f.uri.pathSegments.contains('libreoffice')), isTrue);
  });

  for (final File file in files) {
    final Uint8List bytes = file.readAsBytesSync();
    for (final String mode in roundTripModes) {
      test('${file.uri.pathSegments.last} ($mode)', () {
        final ({Uint8List? saved, List<String> problems}) result = roundTrip(bytes, mode);
        expect(result.problems, isEmpty);
        expect(result.saved, isNotNull);
      });
    }
  }
}
