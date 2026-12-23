@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

WoDocument _read(String name) => WoDocument.read(File('../../test/corpus/$name').readAsBytesSync());

List<Type> _types(WoDocument doc) => doc.body.blocks.map((WoBlock b) => b.runtimeType).toList();

void main() {
  test('every corpus file: A4 page, one section, paragraph ids', () {
    for (final FileSystemEntity file in Directory('../../test/corpus').listSync()) {
      if (!file.path.endsWith('.docx')) {
        continue;
      }
      final WoDocument doc = WoDocument.read((file as File).readAsBytesSync());
      final List<WoSection> sections = doc.sections;
      expect(sections, hasLength(1), reason: file.path);
      expect(sections.single.properties.pageWidth, 11906);
      expect(sections.single.properties.pageHeight, 16838);
      expect(sections.single.properties.marginLeft, 1440);
      expect(sections.single.blocks, doc.body.blocks);
      for (final WoParagraph p in doc.paragraphs) {
        final String? id = p.paraId;
        expect(id == null || woIsValidParaId(id), isTrue, reason: '${file.path}: $id');
      }
    }
  });

  test('Doc_02: formatting and alignment', () {
    final WoDocument doc = _read('Doc_02.docx');
    final List<WoParagraph> ps = doc.paragraphs.toList();
    expect(ps[0].text, startsWith('This second level uses bold, italic and strikethrough'));
    final List<WoRun> runs = ps[0].runs;
    String formatted(bool? Function(WoRunProperties p) get) =>
        runs.where((WoRun r) => get(r.properties) ?? false).map((WoRun r) => r.text).join();
    expect(formatted((WoRunProperties p) => p.bold), contains('bold'));
    expect(formatted((WoRunProperties p) => p.italic), contains('italic'));
    expect(formatted((WoRunProperties p) => p.strike), contains('strikethrough'));
    expect(runs.any((WoRun r) => r.properties.highlight != null), isTrue);
    expect(ps[1].properties.alignment, 'center');
    expect(ps[2].properties.alignment, 'right');
    final Set<String?> fonts = ps[3].runs.map((WoRun r) => r.properties.font).toSet();
    expect(fonts.length, greaterThan(0));
  });

  test('Doc_03: page break', () {
    final WoDocument doc = _read('Doc_03.docx');
    expect(doc.paragraphs.elementAt(4).text, '\f');
  });

  test('Doc_04: list and quote', () {
    final List<WoParagraph> ps = _read('Doc_04.docx').paragraphs.toList();
    for (int i = 0; i < 3; i++) {
      expect(ps[i].properties.styleId, 'ListParagraph');
      expect(ps[i].properties.numbering, (numId: 1, level: 0));
    }
    expect(ps[3].properties.styleId, 'Quote');
    expect(ps[3].properties.spaceBefore, 160);
    expect(ps[3].runs.single.properties.italic, isTrue);
  });

  test('Doc_05: table', () {
    final WoDocument doc = _read('Doc_05.docx');
    expect(_types(doc), <Type>[WoTable, WoParagraph]);
    final WoTable table = doc.body.blocks.first as WoTable;
    expect(table.styleId, 'GridTable4-Accent1');
    expect(table.gridColumns, <int>[3000, 3000, 3000]);
    expect(table.rows, hasLength(5));
    expect(table.rows.first.cells.map((WoTableCell c) => c.paragraphs.single.text), <String>['Stufe', 'Merkmal', 'Status']);
    expect(table.rows.last.cells[1].paragraphs.single.text, 'Tabelle');
    expect(table.rows.first.cells.first.width, 3000);
    // colours of the theme go before those stored with them (9CC2E5)
    final WoBorders edges = table.document.formats.cellFormat(table.rows[1].cells[1]).borders;
    expect((edges.left?.color, edges.right?.color), ('45B0E1', '45B0E1'));
    expect(table.document.formats.cellFormat(table.rows.first.cells.first).shading, '156082');
  });

  test('Doc_06: images', () {
    final List<WoParagraph> ps = _read('Doc_06.docx').paragraphs.toList();
    expect(ps[0].properties.styleId, 'Heading1');
    expect(ps[1].text, '$woObjectCharacter$woObjectCharacter');
    expect(ps[1].runs.every((WoRun r) => !r.isTextOnly), isTrue);
  });

  test('Doc_07: header, footer, footnote reference', () {
    final WoDocument doc = _read('Doc_07.docx');
    final WoSectionProperties section = doc.sections.single.properties;
    expect(section.headerParts, <String, String>{'default': 'word/header.xml'});
    expect(section.footerParts, <String, String>{'default': 'word/footer.xml'});
    expect(doc.paragraphs.first.text, endsWith('no images.$woObjectCharacter'));
  });

  test('Doc_08: table of contents and headings', () {
    final WoDocument doc = _read('Doc_08.docx');
    final WoContentControl toc = doc.body.blocks.first as WoContentControl;
    expect(toc.gallery, 'Table of Contents');
    expect(toc.content.paragraphs.map((WoParagraph p) => p.text).take(2), <String>['First chapter\t1', 'Second chapter\t1']);
    final List<String> headings = <String>[
      for (final WoParagraph p in doc.paragraphs)
        if (p.properties.styleId == 'Heading1' && p.text.isNotEmpty) p.text,
    ];
    expect(headings, <String>['First chapter', 'Second chapter']);
    expect(doc.paragraphs.firstWhere((WoParagraph p) => p.text == 'Second chapter').inlines.whereType<WoOtherInline>()
        .map((WoOtherInline i) => i.elementName), <String>['w:bookmarkStart', 'w:bookmarkEnd']);
  });

  test('every corpus file: bold everywhere, saved and read again', () {
    for (final FileSystemEntity file in Directory('../../test/corpus').listSync()) {
      if (!file.path.endsWith('.docx')) {
        continue;
      }
      final WoDocument doc = WoDocument.read((file as File).readAsBytesSync());
      final String text = doc.text;
      for (final WoParagraph p in doc.paragraphs) {
        for (final WoRun r in p.runs) {
          r.properties.bold = true;
        }
      }
      final WoDocument again = WoDocument.read(doc.save());
      expect(again.text, text, reason: file.path);
      for (final WoParagraph p in again.paragraphs) {
        for (final WoRun r in p.runs) {
          expect(r.properties.bold, isTrue, reason: file.path);
        }
      }
      // other parts are untouched
      for (final String part in doc.package.partNames) {
        if (part != doc.mainPart) {
          expect(again.package.bytesOf(part), WoDocxPackage.read((file).readAsBytesSync()).bytesOf(part), reason: part);
        }
      }
    }
  });

  test('corpus: Word files keep their ids', () {
    for (final FileSystemEntity file in Directory('../../test/corpus').listSync()) {
      if (!file.path.endsWith('.docx')) {
        continue;
      }
      final WoDocument doc = WoDocument.read((file as File).readAsBytesSync());
      final List<String?> before = doc.paragraphs.map((WoParagraph p) => p.paraId).toList();
      expect(doc.ensureParaIds(), 0, reason: file.path);
      expect(doc.paragraphs.map((WoParagraph p) => p.paraId), before);
    }
  });

  test('corpus: files written by LibreOffice get ids in every story', () {
    for (final FileSystemEntity file in Directory('../../test/corpus/libreoffice').listSync()) {
      if (!file.path.endsWith('.docx')) {
        continue;
      }
      final WoDocument doc = WoDocument.read((file as File).readAsBytesSync());
      expect(doc.paragraphs.every((WoParagraph p) => p.paraId == null), isTrue);
      expect(doc.ensureParaIds(), greaterThan(0));
      final WoDocument again = WoDocument.read(doc.save());
      final Set<String> ids = <String>{};
      int count = 0;
      for (final String part in again.storyParts) {
        for (final XmlElement e in again.package.xmlOf(part).descendantElements) {
          if ((e.name.local == 'p' || e.name.local == 'tr') &&
              e.name.namespaceUri == woNsW &&
              e.ancestors.whereType<XmlElement>().every((XmlElement a) => a.name.local != 'Fallback')) {
            final String? id = e.getAttribute('paraId', namespaceUri: woNsW14);
            expect(id != null && woIsValidParaId(id), isTrue, reason: '${file.path} $part');
            ids.add(id!);
            count++;
          }
        }
      }
      expect(ids, hasLength(count), reason: 'unique in ${file.path}');
      expect(again.text, doc.text);
    }
  });
}
