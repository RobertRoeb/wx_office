import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

// A package built in memory from (name, text) pairs, so that these tests also
// run in the browser.
WoDocxPackage _package(List<(String, String)> parts) {
  final Archive archive = Archive();
  for (final (String name, String text) in parts) {
    archive.addFile(ArchiveFile.string(name, text));
  }
  return WoDocxPackage.read(ZipEncoder().encodeBytes(archive));
}

const String _types = '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="xml" ContentType="application/xml"/></Types>';

void main() {
  final WoDocxPackage original = _package(<(String, String)>[
    ('[Content_Types].xml', _types),
    ('a.xml', '<?xml version="1.0"?>\r\n<a x="1"><b /></a>'),
    ('c.bin', 'data'),
  ]);

  test('equal packages', () {
    expect(woComparePackages(original, WoDocxPackage.read(original.save())), isEmpty);
  });

  test('equal as XML is enough for changed XML parts', () {
    final WoDocxPackage written = _package(<(String, String)>[
      ('[Content_Types].xml', _types),
      ('a.xml', '<?xml version="1.0"?><a x="1"><b/></a>'),
      ('c.bin', 'data'),
    ]);
    expect(woComparePackages(original, written), <String>['a.xml: other bytes (41 before, 38 after)']);
    expect(woComparePackages(original, written, changedXml: <String>{'a.xml'}), isEmpty);
  });

  test('differences', () {
    final WoDocxPackage written = _package(<(String, String)>[
      ('a.xml', '<?xml version="1.0"?><a x="2"><b/></a>'),
      ('[Content_Types].xml', _types),
      ('d.bin', 'new'),
    ]);
    final List<String> differences = woComparePackages(original, written, changedXml: <String>{'a.xml'});
    expect(differences, hasLength(4));
    expect(differences[0], 'missing part: c.bin');
    expect(differences[1], 'new part: d.bin');
    expect(differences[2], 'parts in another order from [Content_Types].xml on');
    expect(differences[3], startsWith('a.xml: XML differs at character'));
  });

  test('byte order mark and XML that does not parse', () {
    final Archive archive = Archive()
      ..addFile(ArchiveFile.string('[Content_Types].xml', _types))
      ..addFile(ArchiveFile.bytes('a.xml', Uint8List.fromList(<int>[0xef, 0xbb, 0xbf, ...'<?xml version="1.0"?><a x="1"><b/></a>'.codeUnits])))
      ..addFile(ArchiveFile.string('c.bin', 'data'));
    final WoDocxPackage withBom = WoDocxPackage.read(ZipEncoder().encodeBytes(archive));
    expect(woComparePackages(original, withBom, changedXml: <String>{'a.xml'}), <String>['a.xml: byte order mark added']);
    final WoDocxPackage broken = _package(<(String, String)>[
      ('[Content_Types].xml', _types),
      ('a.xml', '<a><b></a>'),
      ('c.bin', 'data'),
    ]);
    expect(woComparePackages(original, broken, changedXml: <String>{'a.xml'}).single,
        startsWith('a.xml: written part does not parse'));
  });

  test('XML part names', () {
    expect(woIsXmlPartName('word/document.xml'), isTrue);
    expect(woIsXmlPartName('_rels/.rels'), isTrue);
    expect(woIsXmlPartName('customXml/item1.XML'), isTrue);
    expect(woIsXmlPartName('word/media/image1.png'), isFalse);
  });
}
