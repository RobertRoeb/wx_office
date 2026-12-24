import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// A .docx built in memory, so that these tests also run in the browser. A4
// with margins of an inch: the text area is 9026 twips wide.
Uint8List _docx(String body, int mode) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/>'
      '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '</Types>');
  add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>'
      '</Relationships>');
  add('word/settings.xml', '<w:settings xmlns:w="$_w"><w:compat><w:compatSetting w:name="compatibilityMode" '
      'w:uri="http://schemas.microsoft.com/office/word" w:val="$mode"/></w:compat></w:settings>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/document.xml', '<w:document xmlns:w="$_w" xmlns:w14="$woNsW14" xmlns:r="$woNsR"><w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" '
      'w:header="708" w:footer="708" w:gutter="0"/></w:sectPr></w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

WoDocument doc(String body, {int mode = 15}) => WoDocument.read(_docx(body, mode), random: Random(1));

String p(String text, [String pPr = '']) =>
    '<w:p>${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}${text.isEmpty ? '' : '<w:r><w:t xml:space="preserve">$text</w:t></w:r>'}</w:p>';

String tc(String content, {int w = 2000, String pr = ''}) =>
    '<w:tc><w:tcPr><w:tcW w:w="$w" w:type="dxa"/>$pr</w:tcPr>${content.startsWith('<') ? content : p(content)}</w:tc>';

String tr(List<String> cells, [String trPr = '']) =>
    '<w:tr>${trPr.isEmpty ? '' : '<w:trPr>$trPr</w:trPr>'}${cells.join()}</w:tr>';

String tbl(List<String> rows, {List<int> grid = const <int>[2000, 2000, 2000], String width = 'w:w="6000" w:type="dxa"'}) =>
    '<w:tbl><w:tblPr><w:tblW $width/></w:tblPr><w:tblGrid>'
    '${grid.map((int g) => '<w:gridCol w:w="$g"/>').join()}</w:tblGrid>${rows.join()}</w:tbl>';

// Three rows a1 b1 c1, a2 b2 c2, a3 b3 c3; [first] replaces the first ones.
List<String> rows3([List<String> first = const <String>[]]) => <String>[
      ...first,
      for (int r = first.length + 1; r <= 3; r++) tr(<String>[tc('a$r'), tc('b$r'), tc('c$r')]),
    ];

const String span2 = '<w:gridSpan w:val="2"/>';
const String top = '<w:vMerge w:val="restart"/>';
const String below = '<w:vMerge/>';

XmlElement? child(XmlElement? e, String local) =>
    e?.childElements.where((XmlElement c) => c.name.local == local).firstOrNull;
String? val(XmlElement? e, [String name = 'val']) =>
    e?.attributes.where((XmlAttribute a) => a.name.local == name).firstOrNull?.value;

XmlElement bodyOf(WoDocument d) => child(d.package.xmlOf(d.mainPart).rootElement, 'body')!;

String textOf(XmlElement e) =>
    e.descendantElements.where((XmlElement t) => t.name.local == 't').map((XmlElement t) => t.innerText).join();

// The table number [n] in short: the grid, and a line for every row with
// the width of each cell, its merge (v first, ^ others) and its paragraphs.
String shape(WoDocument d, [int n = 0]) {
  final XmlElement table = bodyOf(d).descendantElements.where((XmlElement e) => e.name.local == 'tbl').elementAt(n);
  final StringBuffer out = StringBuffer();
  out.write('${child(table, 'tblGrid')!.childElements.map((XmlElement g) => val(g, 'w')).join(' ')} '
      '= ${val(child(child(table, 'tblPr'), 'tblW'), 'w')}');
  for (final XmlElement row in table.childElements.where((XmlElement e) => e.name.local == 'tr')) {
    final XmlElement? trPr = child(row, 'trPr');
    out.write('\n${trPr == null ? '' : '(${trPr.childElements.map((XmlElement e) => e.name.local + (val(e) ?? '')).join(' ')}) '}');
    out.write(row.childElements.where((XmlElement e) => e.name.local == 'tc').map((XmlElement cell) {
      final XmlElement tcPr = child(cell, 'tcPr')!;
      final XmlElement? merge = child(tcPr, 'vMerge');
      final String s = val(child(tcPr, 'gridSpan')) ?? '';
      return '${val(child(tcPr, 'tcW'), 'w')}${s.isEmpty ? '' : 'x$s'}'
          '${merge == null ? '' : val(merge) == 'restart' ? 'v' : '^'}:'
          '${cell.childElements.where((XmlElement e) => e.name.local != 'tcPr').map((XmlElement e) => e.name.local == 'tbl' ? 'TBL' : textOf(e)).join('/')}';
    }).join(' | '));
  }
  return out.toString();
}

// The blocks of the body: the text of paragraphs, TBL for tables.
List<String> blocks(WoDocument d) => <String>[
      for (final XmlElement e in bodyOf(d).childElements)
        if (e.name.local != 'sectPr') e.name.local == 'tbl' ? 'TBL' : textOf(e),
    ];

WoTextPoint at(WoDocument d, String text, [int offset = 0]) =>
    (paragraph: d.body.paragraphs.firstWhere((WoParagraph p) => p.text == text), offset: offset);

// Applies [edit], checks that undo and redo give the same XML as before and
// after, that the ids are unique and that the result can be read again.
WoChange apply(WoDocument d, WoEdit edit) {
  final String before = bodyOf(d).toXmlString();
  final WoChange change = d.apply(edit);
  final String after = bodyOf(d).toXmlString();
  final WoTextPoint caret = change.caret;
  expect(d.body.paragraphs, contains(caret.paragraph));
  change.undo();
  expect(bodyOf(d).toXmlString(), before);
  expect(d.body.paragraphs, contains(change.caret.paragraph));
  change.redo();
  expect(bodyOf(d).toXmlString(), after);
  expect(change.caret, caret);
  final List<String> ids = <String>[
    for (final XmlElement e in bodyOf(d).descendantElements) ?val(e, 'paraId'),
  ];
  expect(ids.toSet().length, ids.length);
  final WoDocument again = WoDocument.read(d.save());
  expect(again.body.paragraphs.map((WoParagraph p) => p.text), d.body.paragraphs.map((WoParagraph p) => p.text));
  return change;
}

void main() {
  group('insert table', () {
    test('in the text: between the two parts of the paragraph', () {
      final WoDocument d = doc(p('alpha beta', '<w:keepNext/><w:jc w:val="center"/>') + p('end'));
      final WoChange change = apply(d, WoInsertTable(at(d, 'alpha beta').paragraph, 5, rows: 2, columns: 3));
      expect(blocks(d), <String>['alpha', 'TBL', ' beta', 'end']);
      expect(shape(d), '3008 3009 3009 = 0\n3008: | 3009: | 3009:\n3008: | 3009: | 3009:');
      expect(change.caret.paragraph, d.body.paragraphs.elementAt(1));
      // the cells have the formatting of the paragraph
      expect(d.formats.paragraphFormat(change.caret.paragraph).alignment, 'center');
      // Table Grid: borders, no space after
      expect(d.formats.paragraphFormat(change.caret.paragraph).spaceAfter, 0);
      final WoCellFormat format = d.formats.cellFormat(d.cellRange(change.caret.paragraph)!.cells.single);
      expect(format.borders.top!.size, 4);
      expect(format.marginLeft, 108);
      // before Word 2013 the text of the cells is in line with the other text
      final WoDocument old = doc(p('x'), mode: 14);
      apply(old, WoInsertTable(at(old, 'x').paragraph, 0, rows: 1, columns: 2));
      expect(shape(old), '4621 4621 = 0\n4621: | 4621:');
    });

    test('at the start of a paragraph before it, in an empty one too; at the end an empty one follows', () {
      final WoDocument d = doc(p('one') + p('') + p('two'));
      apply(d, WoInsertTable(at(d, 'one').paragraph, 0, rows: 1, columns: 1));
      expect(blocks(d), <String>['TBL', 'one', '', 'two']);
      apply(d, WoInsertTable(d.body.paragraphs.elementAt(2), 0, rows: 1, columns: 1));
      expect(blocks(d), <String>['TBL', 'one', 'TBL', '', 'two']);
      apply(d, WoInsertTable(at(d, 'two').paragraph, 3, rows: 1, columns: 1));
      expect(blocks(d), <String>['TBL', 'one', 'TBL', '', 'two', 'TBL', '']);
      // directly after a table an empty paragraph keeps the two apart
      apply(d, WoInsertTable(at(d, 'one').paragraph, 0, rows: 1, columns: 1));
      expect(blocks(d), <String>['TBL', '', 'TBL', 'one', 'TBL', '', 'two', 'TBL', '']);
    });

    test('the section break stays behind the table', () {
      final WoDocument d = doc(p('ab', '<w:pageBreakBefore/><w:sectPr/>') + p('end'));
      apply(d, WoInsertTable(at(d, 'ab').paragraph, 1, rows: 1, columns: 2));
      expect(blocks(d), <String>['a', 'TBL', 'b', 'end']);
      expect(d.sections, hasLength(2));
      expect(d.sectionIndexOf(at(d, 'b').paragraph), 0);
      expect(d.formats.paragraphFormat(d.body.paragraphs.elementAt(1)).pageBreakBefore, isFalse);
    });

    test('in a cell: as wide as its text', () {
      final WoDocument d = doc(tbl(rows3()) + p('end'));
      apply(d, WoInsertTable(at(d, 'b2').paragraph, 2, rows: 1, columns: 2));
      expect(shape(d), contains('2000:b2/TBL/ |'));
      // (this table has no style: no cell margins)
      final int inner = 2000 - 2 * d.formats.cellFormat(d.cellRange(at(d, 'a1').paragraph)!.cells.single).marginLeft;
      expect(shape(d, 1), startsWith('${inner ~/ 2} ${inner - inner ~/ 2} ='));
    });

    test('sizes out of range are refused', () {
      final WoDocument d = doc(p('x'));
      for (final (int r, int c) in <(int, int)>[(0, 1), (1, 0), (1, 64), (1001, 1)]) {
        expect(() => d.apply(WoInsertTable(at(d, 'x').paragraph, 0, rows: r, columns: c)), throwsA(isA<WoDocxException>()));
      }
      expect(blocks(d), <String>['x']);
    });
  });

  // The expectations are what Word for Mac wrote for the same edits.
  group('rows', () {
    test('new rows look like the one beside them', () {
      final String b1 = p('B1', '<w:jc w:val="center"/><w:rPr><w:b/></w:rPr>');
      final List<String> first = <String>[
        tr(<String>[tc(b1, pr: '<w:shd w:val="clear" w:color="auto" w:fill="FFEE00"/>'), tc('b1'), tc('c1')],
            '<w:cantSplit/><w:trHeight w:val="600"/><w:tblHeader/>'),
      ];
      final WoDocument d = doc(tbl(rows3(first)) + p('end'));
      final WoChange change = apply(d, WoEditTable(at(d, 'b1'), at(d, 'b1'), WoTableAction.insertRowsBelow));
      expect(shape(d), startsWith('2000 2000 2000 = 6000\n'
          '(cantSplit trHeight600 tblHeader) 2000:B1 | 2000:b1 | 2000:c1\n'
          '(cantSplit trHeight600 tblHeader) 2000: | 2000: | 2000:\n2000:a2'));
      final WoCellRange range = d.cellRange(change.caret.paragraph)!;
      expect((range.firstRow, range.firstColumn), (1, 1));
      final WoTableCell copy = range.table.rows[1].cells.first;
      expect(copy.shading, 'FFEE00');
      expect(d.formats.paragraphFormat(copy.paragraphs.single).alignment, 'center');
      expect(d.formats.paragraphMarkFormat(copy.paragraphs.single).bold, isTrue);
      apply(d, WoEditTable(at(d, 'a2'), at(d, 'c3'), WoTableAction.insertRowsAbove));
      expect(shape(d).split('\n').sublist(3), <String>[
        '2000: | 2000: | 2000:', '2000: | 2000: | 2000:', '2000:a2 | 2000:b2 | 2000:c2', '2000:a3 | 2000:b3 | 2000:c3', //
      ]);
    });

    final String merged = tbl(<String>[
      tr(<String>[tc('a1', pr: top), tc('b1'), tc('c1')]),
      tr(<String>[tc('', pr: below), tc('b2'), tc('c2')]),
      tr(<String>[tc('a3'), tc('b3'), tc('c3')]),
    ]);

    test('inside a merged cell a new row belongs to it', () {
      for (final String from in <String>['b1', 'a1']) {
        final WoDocument d = doc(merged + p('end'));
        apply(d, WoEditTable(at(d, from), at(d, from), WoTableAction.insertRowsBelow));
        expect(shape(d), '2000 2000 2000 = 6000\n2000v:a1 | 2000:b1 | 2000:c1\n2000^: | 2000: | 2000:\n'
            '2000^: | 2000:b2 | 2000:c2\n2000:a3 | 2000:b3 | 2000:c3');
      }
      final WoDocument d = doc(merged + p('end'));
      final WoChange change = apply(d, WoEditTable(at(d, 'b1'), at(d, 'b1'), WoTableAction.insertRowsAbove));
      expect(shape(d), startsWith('2000 2000 2000 = 6000\n2000: | 2000: | 2000:\n2000v:a1 |'));
      expect(d.cellRange(change.caret.paragraph)!.firstRow, 0);
      apply(d, WoEditTable(at(d, 'b2'), at(d, 'b2'), WoTableAction.insertRowsBelow));
      expect(shape(d).split('\n')[4], '2000: | 2000: | 2000:');
    });

    test('delete rows; merges that lose a part are repaired', () {
      WoDocument d = doc(merged + p('end'));
      WoChange change = apply(d, WoEditTable(at(d, 'b1'), at(d, 'b1'), WoTableAction.deleteRows));
      expect(shape(d), '2000 2000 2000 = 6000\n2000: | 2000:b2 | 2000:c2\n2000:a3 | 2000:b3 | 2000:c3');
      expect(change.caret.paragraph.text, 'b2');
      d = doc(merged + p('end'));
      change = apply(d, WoEditTable(at(d, 'c3'), at(d, 'c3'), WoTableAction.deleteRows));
      expect(change.caret.paragraph.text, 'c2');
      // the caret does not go into a cell that is merged into another one
      d = doc(merged + p('end'));
      change = apply(d, WoEditTable(at(d, 'a3'), at(d, 'a3'), WoTableAction.deleteRows));
      expect(change.caret.paragraph.text, 'a1');
      change = apply(d, WoEditTable(at(d, 'b1'), at(d, 'c2'), WoTableAction.deleteRows));
      expect(blocks(d), <String>['end']);
      expect(change.caret, at(d, 'end'));
    });
  });

  group('columns', () {
    test('a new column is as wide as the one beside it', () {
      final WoDocument d = doc(tbl(rows3()) + p('end'));
      final WoChange change = apply(d, WoEditTable(at(d, 'b2'), at(d, 'b2'), WoTableAction.insertColumnsRight));
      expect(shape(d), '2000 2000 2000 2000 = 8000\n2000:a1 | 2000:b1 | 2000: | 2000:c1\n'
          '2000:a2 | 2000:b2 | 2000: | 2000:c2\n2000:a3 | 2000:b3 | 2000: | 2000:c3');
      final WoCellRange range = d.cellRange(change.caret.paragraph)!;
      expect((range.firstRow, range.firstColumn), (1, 2));
      // beyond the text area all columns get narrower
      apply(d, WoEditTable(at(d, 'a1'), at(d, 'b1'), WoTableAction.insertColumnsLeft));
      expect(shape(d).split('\n').first, '1504 1505 1504 1504 1505 1504 = 9026');
      expect(shape(d).split('\n')[1], '1504: | 1505: | 1504:a1 | 1504:b1 | 1505: | 1504:c1');
    });

    test('a cell over the place gets wider, one that ends there gets a neighbour', () {
      final String table = tbl(rows3(<String>[tr(<String>[tc('ab', w: 4000, pr: span2), tc('c1')])]));
      WoDocument d = doc(table + p('end'));
      apply(d, WoEditTable(at(d, 'a2'), at(d, 'a2'), WoTableAction.insertColumnsRight));
      expect(shape(d), startsWith('2000 2000 2000 2000 = 8000\n6000x3:ab | 2000:c1\n2000:a2 | 2000: | 2000:b2'));
      d = doc(table + p('end'));
      apply(d, WoEditTable(at(d, 'ab'), at(d, 'ab'), WoTableAction.insertColumnsRight));
      // (as wide as the merged cell: then the table is as wide as the text)
      expect(shape(d).split('\n').first, '1805 1805 3611 1805 = 9026');
      expect(shape(d).split('\n')[1], '3610x2:ab | 3611: | 1805:c1');
    });

    test('widths in percent and no width at all', () {
      WoDocument d = doc(tbl(rows3(), width: 'w:w="2500" w:type="pct"') + p('end'));
      apply(d, WoEditTable(at(d, 'a1'), at(d, 'a1'), WoTableAction.deleteColumns));
      expect(shape(d).split('\n').first, '2000 2000 = 1667');
      d = doc(tbl(rows3(), width: 'w:w="0" w:type="auto"') + p('end'));
      apply(d, WoEditTable(at(d, 'a1'), at(d, 'a1'), WoTableAction.deleteColumns));
      expect(shape(d).split('\n').first, '2000 2000 = 0');
    });

    test('delete columns', () {
      final String table = tbl(rows3(<String>[tr(<String>[tc('ab', w: 4000, pr: span2), tc('c1')])]));
      WoDocument d = doc(table + p('end'));
      WoChange change = apply(d, WoEditTable(at(d, 'b2'), at(d, 'b2'), WoTableAction.deleteColumns));
      expect(shape(d), '2000 2000 = 4000\n2000:ab | 2000:c1\n2000:a2 | 2000:c2\n2000:a3 | 2000:c3');
      expect(change.caret.paragraph.text, 'c2');
      change = apply(d, WoEditTable(at(d, 'c1'), at(d, 'c1'), WoTableAction.deleteColumns));
      expect(change.caret.paragraph.text, 'ab');
      apply(d, WoEditTable(at(d, 'a2'), at(d, 'a2'), WoTableAction.deleteColumns));
      expect(blocks(d), <String>['end']);
      // a column in the middle of a merged cell of another row
      d = doc(tbl(<String>[tr(<String>[tc('abc', w: 6000, pr: '<w:gridSpan w:val="3"/>')]), ...rows3().skip(1)]) + p('end'));
      apply(d, WoEditTable(at(d, 'a2'), at(d, 'b2'), WoTableAction.deleteColumns));
      expect(shape(d), '2000 = 2000\n2000:abc\n2000:c2\n2000:c3');
    });

    test('set and distribute widths', () {
      final WoDocument d = doc(tbl(rows3(<String>[tr(<String>[tc('ab', w: 4000, pr: span2), tc('c1')])])) + p('end'));
      final WoChange change = apply(d, WoSetColumnWidths(at(d, 'b2', 1), const <int>[1000, 3500, 2000]));
      expect(shape(d), startsWith('1000 3500 2000 = 6500\n4500x2:ab | 2000:c1\n1000:a2 | 3500:b2 | 2000:c2'));
      expect(change.caret, at(d, 'b2', 1));
      apply(d, WoEditTable(at(d, 'a2'), at(d, 'b3'), WoTableAction.distributeColumns));
      expect(shape(d).split('\n').first, '2250 2250 2000 = 6500');
      apply(d, WoEditTable(at(d, 'c2'), at(d, 'c2'), WoTableAction.distributeColumns));
      expect(shape(d).split('\n').first, '2166 2167 2167 = 6500');
      expect(() => d.apply(WoSetColumnWidths(at(d, 'a2'), const <int>[100, 100])), throwsA(isA<WoDocxException>()));
      expect(() => d.apply(WoSetColumnWidths(at(d, 'a2'), const <int>[100, 10, 100])), throwsA(isA<WoDocxException>()));
    });
  });

  group('merge and split', () {
    test('merge a block', () {
      final WoDocument d = doc(tbl(rows3()) + p('end'));
      final WoChange change = apply(d, WoEditTable(at(d, 'b2'), at(d, 'a1'), WoTableAction.mergeCells));
      expect(shape(d), '2000 2000 2000 = 6000\n4000x2v:a1/b1/a2/b2 | 2000:c1\n4000x2^: | 2000:c2\n'
          '2000:a3 | 2000:b3 | 2000:c3');
      expect(change.caret.paragraph.text, 'a1');
      final WoCellRange range = d.cellRange(at(d, 'c1').paragraph, at(d, 'a1').paragraph)!;
      expect((range.firstRow, range.lastRow, range.firstColumn, range.lastColumn), (0, 1, 0, 2));
      expect(range.cells, hasLength(3));
    });

    test('merge whole rows into one row, without empty cells', () {
      WoDocument d = doc(tbl(rows3()) + p('end'));
      apply(d, WoEditTable(at(d, 'a1'), at(d, 'c1'), WoTableAction.mergeCells));
      expect(shape(d), '2000 2000 2000 = 6000\n6000x3:a1/b1/c1\n2000:a2 | 2000:b2 | 2000:c2\n2000:a3 | 2000:b3 | 2000:c3');
      d = doc(tbl(<String>[tr(<String>[tc(''), tc('b1'), tc('')]), tr(<String>[tc(''), tc(''), tc('c2')])]) + p('end'));
      final WoParagraph first = d.body.paragraphs.first;
      apply(d, WoEditTable((paragraph: first, offset: 0), at(d, 'c2'), WoTableAction.mergeCells));
      expect(shape(d), '6000 = 6000\n6000:b1/c2');
      d = doc(tbl(<String>[tr(<String>[tc(''), tc('')])], grid: const <int>[2000, 2000], width: 'w:w="4000" w:type="dxa"') + p('end'));
      final List<WoParagraph> two = d.body.paragraphs.take(2).toList();
      apply(d, WoEditTable((paragraph: two[0], offset: 0), (paragraph: two[1], offset: 0), WoTableAction.mergeCells));
      expect(shape(d), '4000 = 4000\n4000:');
      expect(() => d.apply(WoEditTable(WoDocumentPoints(d).first, WoDocumentPoints(d).first, WoTableAction.mergeCells)),
          throwsA(isA<WoDocxException>()));
    });

    test('split into columns', () {
      WoDocument d = doc(tbl(rows3()) + p('end'));
      apply(d, WoSplitCell(at(d, 'a1'), rows: 1, columns: 2));
      expect(shape(d), startsWith('1000 1000 2000 2000 = 6000\n1000:a1 | 1000: | 2000:b1 | 2000:c1\n2000x2:a2 | 2000:b2'));
      d = doc(tbl(rows3(<String>[tr(<String>[tc('ab', w: 4000, pr: span2), tc('c1')])])) + p('end'));
      apply(d, WoSplitCell(at(d, 'ab'), rows: 1, columns: 3));
      expect(shape(d), startsWith('1333 667 666 1334 2000 = 6000\n1333:ab | 1333x2: | 1334: | 2000:c1\n2000x2:a2 | 2000x2:b2 | 2000:c2'));
    });

    test('split into rows', () {
      WoDocument d = doc(tbl(rows3(<String>[tr(<String>[tc('a1'), tc('b1'), tc('c1')], '<w:trHeight w:val="600"/>')])) + p('end'));
      apply(d, WoSplitCell(at(d, 'a1'), rows: 2, columns: 1));
      expect(shape(d), startsWith('2000 2000 2000 = 6000\n(trHeight300) 2000:a1 | 2000v:b1 | 2000v:c1\n'
          '(trHeight300) 2000: | 2000^: | 2000^:\n2000:a2 |'));
      // a merged cell gives its rows back
      d = doc(tbl(rows3()) + p('end'));
      apply(d, WoEditTable(at(d, 'a1'), at(d, 'a2'), WoTableAction.mergeCells));
      apply(d, WoSplitCell(at(d, 'a1'), rows: 2, columns: 1));
      expect(shape(d), '2000 2000 2000 = 6000\n2000:a1/a2 | 2000:b1 | 2000:c1\n2000: | 2000:b2 | 2000:c2\n'
          '2000:a3 | 2000:b3 | 2000:c3');
      // columns and rows at once, over a merged cell
      apply(d, WoEditTable(at(d, 'b1'), at(d, 'b2'), WoTableAction.mergeCells));
      apply(d, WoSplitCell(at(d, 'b1'), rows: 3, columns: 2));
      expect(shape(d), '2000 1000 1000 2000 = 6000\n2000:a1/a2 | 1000:b1/b2 | 1000: | 2000:c1\n'
          '2000v: | 1000: | 1000: | 2000v:c2\n2000^: | 1000: | 1000: | 2000^:\n2000:a3 | 2000x2:b3 | 2000:c3');
      expect(() => d.apply(WoSplitCell(at(d, 'c1'), rows: 1, columns: 60)), throwsA(isA<WoDocxException>()));
    });
  });

  test('clear cells: a block, not the text between', () {
    final WoDocument d = doc(tbl(rows3()) + p('end'));
    apply(d, WoEditTable(at(d, 'a1'), at(d, 'b2'), WoTableAction.clearCells));
    expect(shape(d), startsWith('2000 2000 2000 = 6000\n2000: | 2000: | 2000:c1\n2000: | 2000: | 2000:c2\n2000:a3'));
  });

  test('background, borders and vertical alignment of cells', () {
    final WoDocument d = doc(p('x') + p('end'));
    d.apply(WoInsertTable(at(d, 'x').paragraph, 0, rows: 3, columns: 3));
    WoTableCell cell(int r, int c) => d.cellRange(d.body.paragraphs.first)!.table.rows[r].cells[c];
    WoTextPoint point(int r, int c) => (paragraph: cell(r, c).paragraphs.first, offset: 0);
    WoCellFormat format(int r, int c) => d.formats.cellFormat(cell(r, c));
    final WoTextPoint outside = point(2, 2);
    final WoChange change = apply(d,
        WoFormatCells(point(0, 0), point(1, 1), const WoCellSettings(shading: '00ff00', verticalAlignment: 'center')));
    expect(change.moved(outside), point(2, 2));
    expect(format(1, 1).shading, '00FF00');
    expect(format(1, 1).verticalAlignment, 'center');
    expect(format(1, 2).shading, isNull);
    apply(d, WoFormatCells(point(0, 0), point(0, 0), const WoCellSettings(shading: 'none')));
    expect(format(0, 0).shading, isNull);
    bool line(WoBorder? b) => b != null && b.style != 'nil' && b.style != 'none';
    // no border around the middle cell: its neighbours give theirs up too
    apply(d, WoFormatCells(point(1, 1), point(1, 1), const WoCellSettings(borders: WoCellBorders.none)));
    expect(<WoBorder?>[format(1, 1).borders.top, format(0, 1).borders.bottom, format(1, 0).borders.right,
      format(1, 2).borders.left, format(2, 1).borders.top].map(line), everyElement(isFalse));
    expect(line(format(0, 1).borders.top), isTrue);
    apply(d, WoFormatCells(point(1, 1), point(1, 1), const WoCellSettings(borders: WoCellBorders.bottom)));
    expect(line(format(1, 1).borders.bottom), isTrue);
    expect(line(format(1, 1).borders.top), isFalse);
    apply(d, WoFormatCells(point(0, 0), point(2, 2), const WoCellSettings(borders: WoCellBorders.none)));
    expect(line(format(1, 1).borders.bottom), isFalse);
    apply(d, WoFormatCells(point(0, 0), point(2, 2), const WoCellSettings(borders: WoCellBorders.outside)));
    expect(line(format(0, 0).borders.left), isTrue);
    expect(line(format(0, 0).borders.right), isFalse);
    apply(d, WoFormatCells(point(0, 0), point(2, 2), const WoCellSettings(borders: WoCellBorders.inside)));
    expect(line(format(0, 0).borders.right), isTrue);
    expect(() => d.apply(WoFormatCells(point(0, 0), point(0, 0), const WoCellSettings(shading: 'red'))),
        throwsA(isA<WoDocxException>()));
    expect(() => d.apply(WoFormatCells(at(d, 'end'), point(0, 0), const WoCellSettings(shading: 'none'))),
        throwsA(isA<WoDocxException>()));
  });

  test('ranges: next and previous cell, nested tables', () {
    final WoDocument d = doc(tbl(<String>[
          tr(<String>[tc('a1', pr: top), tc('b1'), tc(tbl(rows3().map((String r) => r.replaceAllMapped(RegExp('>([abc][123])<'), (Match m) => '>n${m[1]}<')).toList()) + p('c1'))]),
          tr(<String>[tc('', pr: below), tc('b2'), tc('c2')]),
        ]) +
        p('end'));
    WoCellRange range(String a, [String? b]) => d.cellRange(at(d, a).paragraph, b == null ? null : at(d, b).paragraph)!;
    String? text(WoTableCell? cell) => cell?.paragraphs.last.text;
    expect(d.cellRange(at(d, 'end').paragraph), isNull);
    expect(d.cellRange(at(d, 'a1').paragraph, at(d, 'end').paragraph), isNull);
    expect(range('a1').isSingleCell, isTrue);
    expect((range('a1').firstRow, range('a1').lastRow), (0, 1));
    expect(text(range('a1').next), 'b1');
    expect(text(range('c1').next), 'b2');
    expect(text(range('b2').previous), 'c1');
    expect(range('c2').next, isNull);
    expect(range('a1').previous, isNull);
    expect(range('na1', 'nb2').rowCount, 3);
    expect(range('na1', 'b2').rowCount, 2);
    expect(range('na1', 'b2').isSingleCell, isFalse);
    // a cell of the outer table and one of the table in the same cell
    expect(range('na1', 'c1').isSingleCell, isTrue);
  });

  test('tables are copied with the text around them', () {
    final WoDocument d = doc(p('before') + tbl(rows3()) + p('after') + p('end'));
    final WoFragment fragment = d.copyFragment(at(d, 'before', 3), at(d, 'after', 2));
    expect(fragment.text, 'ore\na1\tb1\tc1\na2\tb2\tc2\na3\tb3\tc3\naf');
    WoChange change = apply(d, WoInsertFragment(at(d, 'end').paragraph, 1, fragment));
    expect(blocks(d), <String>['before', 'TBL', 'after', 'eore', 'TBL', 'afnd']);
    expect(shape(d, 1), shape(d));
    expect((change.caret.paragraph.text, change.caret.offset), ('afnd', 2));
    // into another document: Table Grid is found or added
    d.apply(WoInsertTable(at(d, 'after').paragraph, 5, rows: 1, columns: 1));
    final WoDocument other = doc(p('x'));
    final WoFragment read = WoFragment.fromXml(d.copyFragment(at(d, 'after'), at(d, 'eore', 1)).toXml());
    change = apply(other, WoInsertFragment(at(other, 'x').paragraph, 0, read));
    expect(blocks(other), <String>['after', 'TBL', '', 'ex']);
    expect(other.formats.cellFormat(other.cellRange(other.body.paragraphs.elementAt(1))!.cells.single).borders.top, isNotNull);
  });

  test('a table style with its options, and header rows on every page', () {
    final WoDocument d = WoDocument.blank();
    WoTable table() => d.body.blocks.whereType<WoTable>().first;
    WoTextPoint point(int r, int c) => (paragraph: table().rows[r].cells[c].paragraphs.first, offset: 0);
    String? shading(int r, int c) => d.formats.cellFormat(table().rows[r].cells[c]).shading;
    WoRunFormat text(int r, int c) => d.formats.paragraphMarkFormat(point(r, c).paragraph);
    d.apply(WoInsertTable(d.body.paragraphs.first, 0, rows: 4, columns: 3));
    expect(table().styleName, 'Table Grid');
    expect(table().look, const WoTableLook());
    // borders and backgrounds set by hand go, a style is added once
    apply(d, WoFormatCells(point(0, 0), point(3, 2), const WoCellSettings(shading: 'FF0000', borders: WoCellBorders.none)));
    apply(d, WoFormatTable(point(1, 1), style: 'Grid Table 4 Accent 1'));
    apply(d, WoFormatTable(point(1, 1), style: 'grid table 4 accent 1'));
    expect(table().styleName, 'Grid Table 4 Accent 1');
    expect(table().styleId, 'GridTable4-Accent1');
    expect(
        d.package.xmlOf(d.package.stylesPart!).descendantElements.where((XmlElement e) => val(e, 'styleId') == 'GridTable4-Accent1'),
        hasLength(1));
    expect(<String?>[for (int r = 0; r < 4; r++) shading(r, 1)], <String?>['4472C4', 'D9E2F3', null, 'D9E2F3']);
    expect((text(0, 1).color, text(0, 1).bold, text(1, 1).bold, text(1, 0).bold), ('FFFFFF', true, false, true));
    expect(woBorderVisible(d.formats.cellFormat(table().rows[2].cells[1]).borders.top), isTrue);

    const WoTableLook look = WoTableLook(firstRow: false, lastRow: true, firstColumn: false, horizontalBands: false);
    apply(d, WoFormatTable(point(0, 0), look: look));
    expect(table().look, look);
    expect(shading(0, 1), isNull);
    expect((text(0, 1).bold, text(3, 1).bold, text(1, 0).bold), (false, true, false));
    expect(bodyOf(d).toXmlString(), contains('w:tblLook w:val="0640"'));

    apply(d, WoFormatTable(point(0, 0), headerRows: 2));
    expect(table().headerRows, 2);
    apply(d, WoFormatTable(point(0, 0), headerRows: 0));
    expect(table().headerRows, 0);
    expect(bodyOf(d).toXmlString(), isNot(contains('trPr')));

    expect(() => d.apply(WoFormatTable(point(0, 0), style: 'No Such Style')), throwsA(isA<WoDocxException>()));
    expect(() => d.apply(WoFormatTable(point(0, 0), headerRows: 5)), throwsA(isA<WoDocxException>()));
  });

  test('every built-in table style, also for a document without styles and theme', () {
    final WoDocument d = doc(tbl(rows3()) + p('end'));
    for (final String name in woBuiltInTableStyles) {
      apply(d, WoFormatTable(at(d, 'a1'), style: name));
      expect(d.body.blocks.whereType<WoTable>().first.styleName, name);
    }
    final String styles = d.package.xmlOf(d.package.stylesPart!).toXmlString();
    expect(styles, isNot(contains('themeColor')));
    expect(styles, contains('w:fill="ED7D31"'));

    final Map<String, WoTableStyleSample> samples = d.tableStyleSamples();
    expect(samples.keys, woBuiltInTableStyles);
    expect(samples['Grid Table 5 Dark Accent 6']!.rows[0][2].cell.shading, '70AD47');
    expect(samples['Table Grid']!.rows[4][4].cell.shading, isNull);
  });
}

extension WoDocumentPoints on WoDocument {
  WoTextPoint get first => (paragraph: body.paragraphs.first, offset: 0);
}
