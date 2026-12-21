@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:xml/xml.dart';
import 'package:wo_docx/wo_docx.dart';

// The .docx files of test/corpus (only in the VM: the browser cannot read
// files).
List<File> _corpus() {
  final Directory dir = Directory('../../test/corpus');
  return dir.listSync().whereType<File>().where((File f) => f.path.endsWith('.docx')).toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
}

void main() {
  final List<File> files = _corpus();

  test('corpus found', () {
    expect(files, isNotEmpty);
  });

  for (final File file in files) {
    final String name = file.uri.pathSegments.last;
    group(name, () {
      final Uint8List bytes = file.readAsBytesSync();

      test('main document, content types, relationships', () {
        final WoDocxPackage package = WoDocxPackage.read(bytes);
        final String main = package.mainDocumentPart;
        expect(main, 'word/document.xml');
        expect(package.contentTypeOf(main), woContentTypeDocument);
        for (final String part in package.partNames) {
          if (part.endsWith('/') || part == WoDocxPackage.contentTypesPart || part.endsWith('.rels')) {
            continue;
          }
          expect(package.contentTypeOf(part), isNotNull, reason: 'content type of $part');
        }
        // every internal target of the document and the package exists
        for (final String source in <String>['', main]) {
          for (final WoRelationship rel in package.relationshipsOf(source)) {
            if (!rel.isExternal) {
              expect(package.hasPart(rel.targetPart), isTrue, reason: '${rel.id} -> ${rel.target}');
            }
          }
        }
      });

      test('styles, settings and numbering found', () {
        final WoDocxPackage package = WoDocxPackage.read(bytes);
        expect(package.stylesPart, 'word/styles.xml');
        expect(package.settingsPart, 'word/settings.xml');
        expect(package.numberingPart, package.hasPart('word/numbering.xml') ? 'word/numbering.xml' : isNull);
      });

      test('all XML parts rewritten from their trees: equal as XML', () {
        final WoDocxPackage package = WoDocxPackage.read(bytes);
        final List<String> xmlParts = <String>[
          for (final String part in package.partNames)
            if (part.endsWith('.xml') || part.endsWith('.rels')) part,
        ];
        for (final String part in xmlParts) {
          package.xmlOf(part);
          package.markXmlChanged(part);
        }
        final WoDocxPackage again = WoDocxPackage.read(package.save());
        final WoDocxPackage original = WoDocxPackage.read(bytes);
        expect(again.partNames, original.partNames);
        for (final String part in original.partNames) {
          if (xmlParts.contains(part)) {
            expect(_canonical(again.xmlOf(part)), _canonical(original.xmlOf(part)), reason: part);
            final bool bom = original.bytesOf(part)![0] == 0xef;
            expect(again.bytesOf(part)![0] == 0xef, bom, reason: 'byte order mark of $part');
          } else {
            expect(again.bytesOf(part), original.bytesOf(part), reason: part);
          }
        }
      });

      test('written back: same parts, same order, same bytes', () {
        final WoDocxPackage package = WoDocxPackage.read(bytes);
        final WoDocxPackage again = WoDocxPackage.read(package.save());
        expect(again.partNames, package.partNames);
        for (final String part in package.partNames) {
          expect(again.bytesOf(part), package.bytesOf(part), reason: part);
        }
      });
    });
  }
}

// The XML as written by the xml package from a freshly parsed tree, so that
// `<a />` and `<a/>` compare equal.
String _canonical(XmlDocument doc) => XmlDocument.parse(doc.toXmlString()).toXmlString();
