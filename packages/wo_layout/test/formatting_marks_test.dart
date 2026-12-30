import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

Uint8List _docx(String body) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/document.xml', '<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

// The marks of all lines, one list for each line.
List<List<WoFormattingMark>> _marks(String body) {
  final WoDocument document = WoDocument.read(_docx(body));
  return <List<WoFormattingMark>>[
    for (final WoPage page in woLayoutDocument(document).pages)
      for (final WoPlacedLine line in page.lines) woFormattingMarks(document, line),
  ];
}

List<String> _kinds(List<WoFormattingMark> marks) => <String>[for (final WoFormattingMark m in marks) m.kind.name];

void main() {
  test('spaces, tabs, line breaks and the end of the paragraph', () {
    final List<List<WoFormattingMark>> lines = _marks('<w:p><w:r><w:t xml:space="preserve">a  b\u00A0c</w:t>'
        '<w:tab/><w:t>d</w:t><w:br/><w:t>e</w:t></w:r></w:p><w:p/>');
    expect(lines.map(_kinds).toList(), <List<String>>[
      <String>['space', 'space', 'fixedSpace', 'tab', 'lineBreak'],
      <String>['paragraph'],
      <String>['paragraph'],
    ]);
    // one after the other, none over the next
    final List<WoFormattingMark> first = lines.first;
    for (int i = 1; i < first.length; i++) {
      expect(first[i].x, greaterThanOrEqualTo(first[i - 1].x + first[i - 1].width), reason: '$i');
    }
    expect(first[2].width, greaterThan(0));
    expect(lines[1].single.x, greaterThan(0), reason: 'after the text');
    expect(lines[2].single.x, 0);
    expect(lines[1].single.box!.text, '\u00B6');
  });

  test('the mark of an empty paragraph follows the alignment', () {
    final List<List<WoFormattingMark>> lines =
        _marks('<w:p><w:pPr><w:jc w:val="center"/></w:pPr></w:p><w:p><w:pPr><w:jc w:val="right"/></w:pPr></w:p>');
    final int right = lines[1].single.x;
    expect(lines[0].single.x, right ~/ 2);
    expect(right, greaterThan(5000));
  });

  test('page and section breaks reach to the end of the line', () {
    final List<List<WoFormattingMark>> lines = _marks('<w:p><w:r><w:t>a</w:t><w:br w:type="page"/><w:t>b</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:sectPr/></w:pPr><w:r><w:t>c</w:t></w:r></w:p>'
        '<w:p/><w:sectPr><w:type w:val="continuous"/></w:sectPr>');
    expect(lines.map(_kinds).toList(), <List<String>>[
      <String>['pageBreak'], <String>['paragraph'], <String>['sectionBreak'], <String>['paragraph'], //
    ]);
    expect(lines[0].single.width, greaterThan(5000));
    expect(lines[2].single.startsWith, 'continuous');
  });

  test('a paragraph that ends with a page break has its mark behind the line', () {
    final List<WoFormattingMark> marks = _marks('<w:p><w:r><w:br w:type="page"/></w:r></w:p><w:p/>').first;
    expect(_kinds(marks), <String>['pageBreak', 'paragraph']);
    expect(marks[1].x, marks[0].x + marks[0].width);
    expect(marks[1].x, greaterThan(5000));
  });

  test('the last paragraph of a cell has the mark of the cell', () {
    final List<List<WoFormattingMark>> lines = _marks('<w:tbl><w:tblGrid><w:gridCol w:w="2000"/></w:tblGrid>'
        '<w:tr><w:tc><w:p/><w:p/></w:tc></w:tr></w:tbl><w:p/>');
    expect(lines.map((List<WoFormattingMark> m) => m.single.kind.name).toList(), <String>['paragraph', 'cell', 'paragraph']);
  });

  test('what follows a list label is no tab of the text', () {
    final WoDocument document = WoDocument.blank();
    final WoTextPoint at = (paragraph: document.body.paragraphs.first, offset: 0);
    document.apply(WoSetList(at, at, WoListKind.bullet));
    final WoPlacedLine line = woLayoutDocument(document).pages.first.lines.first;
    final WoFormattingMark mark = woFormattingMarks(document, line).single;
    expect(mark.kind, WoFormattingMarkKind.paragraph);
    expect(mark.x, greaterThan(line.line.boxes.first.x), reason: 'after the label');
  });
}
