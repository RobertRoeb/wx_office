import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';
import 'package:wo_docx/wo_docx.dart';

// A minimal .docx built in memory, so that this test also runs in the
// browser (dart test -p chrome).
Uint8List _minimalDocx() {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml" />'
      '<Default Extension="xml" ContentType="application/xml" />'
      '<Default Extension="PNG" ContentType="image/png" />'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument" />'
      '</Types>');
  add('_rels/.rels', '<?xml version="1.0" encoding="UTF-8"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="/word/document.xml" />'
      '</Relationships>');
  add('word/_rels/document.xml.rels', '<?xml version="1.0" encoding="UTF-8"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelStyles" Target="styles.xml" />'
      '<Relationship Id="rId2" Type="image" Target="../media/my%20image.png" />'
      '<Relationship Id="rId4" Type="$woRelNumbering" Target="numbering.xml" />'
      '<Relationship Id="rId3" Type="hyperlink" Target="https://example.com/" TargetMode="External" />'
      '</Relationships>');
  archive.addFile(ArchiveFile.bytes('word/document.xml', <int>[
    0xef, 0xbb, 0xbf, // UTF-8 byte order mark, as Word writes it
    ...utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body><w:p><w:r><w:t xml:space="preserve">Grüße </w:t></w:r></w:p></w:body></w:document>'),
  ]));
  add('word/styles.xml', '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" />');
  archive.addFile(ArchiveFile.bytes('media/my image.png', <int>[0x89, 0x50, 0x4e, 0x47]));
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  group('part names', () {
    test('relationships part of a part', () {
      expect(woRelationshipsPartOf('word/document.xml'), 'word/_rels/document.xml.rels');
      expect(woRelationshipsPartOf(''), '_rels/.rels');
      expect(woRelationshipsPartOf('a.xml'), '_rels/a.xml.rels');
    });

    test('targets resolved against the source part', () {
      expect(woResolvePartName('word/document.xml', 'styles.xml'), 'word/styles.xml');
      expect(woResolvePartName('word/document.xml', '../media/a.png'), 'media/a.png');
      expect(woResolvePartName('word/document.xml', './theme/theme1.xml'), 'word/theme/theme1.xml');
      expect(woResolvePartName('word/document.xml', '/word/x.xml'), 'word/x.xml');
      expect(woResolvePartName('', 'word/document.xml'), 'word/document.xml');
      expect(woResolvePartName('word/document.xml', 'a%20b.png'), 'word/a b.png');
    });
  });

  group('package in memory', () {
    final Uint8List bytes = _minimalDocx();

    test('reads parts, content types and relationships', () {
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      expect(package.partNames.first, '[Content_Types].xml');
      expect(package.mainDocumentPart, 'word/document.xml');
      expect(package.contentTypeOf('word/document.xml'), woContentTypeDocument);
      expect(package.contentTypeOf('media/my image.png'), 'image/png'); // extension without case
      expect(package.contentTypeOf('word/_rels/document.xml.rels'),
          'application/vnd.openxmlformats-package.relationships+xml');
      final List<WoRelationship> rels = package.relationshipsOf('word/document.xml');
      expect(rels.map((WoRelationship r) => r.id), <String>['rId1', 'rId2', 'rId4', 'rId3']);
      expect(rels[1].targetPart, 'media/my image.png');
      expect(package.hasPart(rels[1].targetPart), isTrue);
      expect(rels[3].isExternal, isTrue);
      expect(rels[3].targetPart, 'https://example.com/');
      expect(package.stylesPart, 'word/styles.xml');
      expect(package.numberingPart, isNull); // relationship without part
      expect(package.settingsPart, isNull);
      expect(package.relationshipsOf('word/styles.xml'), isEmpty);
    });

    test('writes back the same parts with the same bytes', () {
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      final WoDocxPackage again = WoDocxPackage.read(package.save());
      expect(again.partNames, package.partNames);
      for (final String name in package.partNames) {
        expect(again.bytesOf(name), package.bytesOf(name), reason: name);
      }
    });

    test('replaces one part only', () {
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      final List<int> changed = utf8.encode('<w:document xmlns:w="x"><w:body/></w:document>');
      package.setBytes('word/document.xml', changed);
      expect(package.isChanged('word/document.xml'), isTrue);
      expect(package.isChanged('_rels/.rels'), isFalse);
      final WoDocxPackage again = WoDocxPackage.read(package.save());
      expect(again.bytesOf('word/document.xml'), changed);
      expect(again.bytesOf('_rels/.rels'), package.bytesOf('_rels/.rels'));
      expect(again.partNames, package.partNames);
    });

    test('XML parts: read only keeps the bytes', () {
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      final XmlDocument doc = package.xmlOf('word/document.xml');
      expect(identical(package.xmlOf('word/document.xml'), doc), isTrue);
      expect(doc.findAllElements('w:t').single.innerText, 'Grüße ');
      expect(package.isChanged('word/document.xml'), isFalse);
      final WoDocxPackage again = WoDocxPackage.read(package.save());
      expect(again.bytesOf('word/document.xml'), package.bytesOf('word/document.xml'));
    });

    test('XML parts: a changed tree is written, with its byte order mark', () {
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      final XmlDocument doc = package.xmlOf('word/document.xml');
      doc.findAllElements('w:t').single.innerText = 'Hallo <Welt> & Grüße';
      package.markXmlChanged('word/document.xml');
      expect(package.isChanged('word/document.xml'), isTrue);
      expect(package.isChanged('word/styles.xml'), isFalse);
      final WoDocxPackage again = WoDocxPackage.read(package.save());
      final Uint8List written = again.bytesOf('word/document.xml')!;
      expect(written.sublist(0, 3), <int>[0xef, 0xbb, 0xbf]);
      final XmlDocument read = again.xmlOf('word/document.xml');
      expect(read.findAllElements('w:t').single.innerText, 'Hallo <Welt> & Grüße');
      expect(read.findAllElements('w:t').single.getAttribute('xml:space'), 'preserve');
      expect(read.declaration?.getAttribute('standalone'), 'yes');
      expect(again.bytesOf('word/styles.xml'), package.bytesOf('word/styles.xml'));
      expect(again.partNames, package.partNames);
    });

    test('XML parts: a changed .rels part changes the relationships', () {
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      expect(package.relationshipsOf('word/document.xml'), hasLength(4));
      final XmlDocument rels = package.xmlOf('word/_rels/document.xml.rels');
      rels.rootElement.children.removeAt(0);
      package.markXmlChanged('word/_rels/document.xml.rels');
      expect(package.relationshipsOf('word/document.xml'), hasLength(3));
      expect(package.stylesPart, isNull);
    });

    test('errors', () {
      expect(() => WoDocxPackage.read(bytes).xmlOf('word/nothing.xml'), throwsA(isA<WoDocxException>()));
      expect(() => WoDocxPackage.read(bytes).markXmlChanged('word/styles.xml'), throwsA(isA<WoDocxException>()));
      expect(() => WoDocxPackage.read(<int>[1, 2, 3]), throwsA(isA<WoDocxException>()));
      final WoDocxPackage package = WoDocxPackage.read(bytes);
      expect(() => package.setBytes('word/nothing.xml', <int>[]), throwsA(isA<WoDocxException>()));
    });
  });
}
