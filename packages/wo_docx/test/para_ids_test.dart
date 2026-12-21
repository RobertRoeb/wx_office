import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

// A document with a header; [rootAttributes] are put on both roots.
Uint8List _docx(String body, String header, {String rootAttributes = ''}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId2" Type="$_rel/header" Target="header1.xml"/></Relationships>');
  add('word/document.xml', '<w:document xmlns:w="$_w" $rootAttributes><w:body>$body</w:body></w:document>');
  add('word/header1.xml', '<w:hdr xmlns:w="$_w" $rootAttributes>$header</w:hdr>');
  return ZipEncoder().encodeBytes(archive);
}

List<String?> _ids(XmlDocument xml) => <String?>[
      for (final XmlElement e in xml.descendantElements)
        if (e.name.local == 'p' || e.name.local == 'tr')
          e.attributes
              .where((XmlAttribute a) => a.name.local == 'paraId' && a.name.namespaceUri == woNsW14)
              .map((XmlAttribute a) => a.value)
              .firstOrNull,
    ];

void main() {
  test('missing ids: namespace declared, mc:Ignorable added', () {
    final WoDocument doc = WoDocument.read(
        _docx('<w:p/><w:tbl><w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl>', '<w:p/>'), random: Random(1));
    expect(doc.storyParts, <String>['word/document.xml', 'word/header1.xml']);
    expect(doc.ensureParaIds(), 4);
    expect(doc.isModified, isTrue);
    final WoDocxPackage saved = WoDocxPackage.read(doc.save());
    for (final String part in doc.storyParts) {
      final XmlDocument xml = saved.xmlOf(part);
      final XmlElement root = xml.rootElement;
      expect(root.getAttribute('xmlns:w14'), woNsW14);
      expect(root.getAttribute('xmlns:mc'), woNsMc);
      expect(root.getAttribute('mc:Ignorable'), 'w14');
      for (final String? id in _ids(xml)) {
        expect(woIsValidParaId(id!), isTrue);
      }
    }
    final List<String?> all = <String?>[
      for (final String part in doc.storyParts) ..._ids(saved.xmlOf(part)),
    ];
    expect(all, hasLength(4));
    expect(all.toSet(), hasLength(4));
  });

  test('existing ids stay; duplicates and invalid ids get new ones', () {
    const String ns = 'xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml" '
        'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" mc:Ignorable="w14 w15"';
    final WoDocument doc = WoDocument.read(
        _docx('<w:p w14:paraId="11111111"/><w:p w14:paraId="22222222"/><w:p w14:paraId="11111111"/>'
            '<w:p w14:paraId="9ABCDEF0"/><w:p w14:paraId="abc"/>',
            '<w:p w14:paraId="22222222"/><w:p w14:paraId="33333333"/>',
            rootAttributes: ns),
        random: Random(2));
    expect(doc.ensureParaIds(), 4);
    final WoDocxPackage saved = WoDocxPackage.read(doc.save());
    final List<String?> body = _ids(saved.xmlOf('word/document.xml'));
    final List<String?> header = _ids(saved.xmlOf('word/header1.xml'));
    expect(body.take(2), <String>['11111111', '22222222']);
    expect(header[1], '33333333');
    final List<String?> all = <String?>[...body, ...header];
    expect(all.toSet(), hasLength(7));
    expect(all.every((String? id) => woIsValidParaId(id!)), isTrue);
    expect(saved.xmlOf('word/document.xml').rootElement.getAttribute('mc:Ignorable'), 'w14 w15');
    expect(doc.ensureParaIds(), 0);
  });

  test('an other prefix for w14, the prefix w14 taken, mc:Fallback skipped', () {
    final WoDocument doc = WoDocument.read(
        _docx('<w:p x:paraId="44444444"/><w:p/>'
            '<mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006">'
            '<mc:Choice><w:p/></mc:Choice><mc:Fallback><w:p/></mc:Fallback></mc:AlternateContent>',
            '<w:p/>',
            rootAttributes: 'xmlns:x="http://schemas.microsoft.com/office/word/2010/wordml" xmlns:w14="urn:other"'),
        random: Random(3));
    expect(doc.ensureParaIds(), 3);
    final XmlElement root = WoDocxPackage.read(doc.save()).xmlOf('word/document.xml').rootElement;
    expect(root.toXmlString(), contains('<w:p x:paraId="44444444"/><w:p x:paraId="'));
    expect(root.findAllElements('mc:Fallback').single.toXmlString(), '<mc:Fallback><w:p/></mc:Fallback>');
    expect(root.getAttribute('mc:Ignorable'), 'x');
  });

  test('new ids are unique; an unchanged document is saved as read', () {
    final Uint8List bytes = _docx('<w:p/>', '<w:p/>');
    final WoDocument doc = WoDocument.read(bytes);
    final WoDocxPackage original = WoDocxPackage.read(bytes);
    final WoDocxPackage saved = WoDocxPackage.read(doc.save());
    expect(saved.bytesOf('word/document.xml'), original.bytesOf('word/document.xml'));
    final Set<String> ids = <String>{for (int i = 0; i < 1000; i++) doc.newParaId()};
    expect(ids, hasLength(1000));
    expect(ids.every(woIsValidParaId), isTrue);
  });
}
