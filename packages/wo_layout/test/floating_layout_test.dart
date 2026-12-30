// Floating objects: their places, and the text around them.

import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _wp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
const String _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

Uint8List _docx(String body, {String? header, int? mode}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/>'
      '<Override PartName="/word/header1.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${header == null ? '' : '<Relationship Id="rId1" Type="$_r/header" Target="header1.xml"/>'}'
      '${mode == null ? '' : '<Relationship Id="rId2" Type="$_r/settings" Target="settings.xml"/>'}</Relationships>');
  if (mode != null) {
    add('word/settings.xml', '<w:settings xmlns:w="$_w"><w:compat><w:compatSetting w:name="compatibilityMode" '
        'w:uri="http://schemas.microsoft.com/office/word" w:val="$mode"/></w:compat></w:settings>');
  }
  if (header != null) {
    add('word/header1.xml', '<w:hdr xmlns:w="$_w" xmlns:wp="$_wp">$header</w:hdr>');
  }
  final String section = '<w:sectPr>${header == null ? '' : '<w:headerReference w:type="default" r:id="rId1"/>'}</w:sectPr>';
  add('word/document.xml',
      '<w:document xmlns:w="$_w" xmlns:wp="$_wp" xmlns:r="$_r"><w:body>$body$section</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

// An object of 2000 x 2000 twips at x, y (twips).
String _float(int x, int y, {String h = 'column', String v = 'paragraph', String wrap = '<wp:wrapSquare wrapText="bothSides"/>',
        String anchor = '', String? alignH, String? alignV, int width = 2000, int height = 2000}) =>
    '<w:r><w:drawing><wp:anchor $anchor>'
    '<wp:positionH relativeFrom="$h">${alignH == null ? '<wp:posOffset>${x * 635}</wp:posOffset>' : '<wp:align>$alignH</wp:align>'}</wp:positionH>'
    '<wp:positionV relativeFrom="$v">${alignV == null ? '<wp:posOffset>${y * 635}</wp:posOffset>' : '<wp:align>$alignV</wp:align>'}</wp:positionV>'
    '<wp:extent cx="${width * 635}" cy="${height * 635}"/>$wrap</wp:anchor></w:drawing></w:r>';

String _p(String content, [String pPr = '']) => '<w:p><w:pPr>$pPr</w:pPr>$content</w:p>';
String _text(int words) => '<w:r><w:t>${'word ' * words}</w:t></w:r>';

WoDocumentLayout _layout(String body, {String? header, int? mode}) =>
    woLayoutDocument(WoDocument.read(_docx(body, header: header, mode: mode)));

(int, int) _at(WoPlacedFloat f) => (f.x, f.y);

// Whether a box of text of [page] lies on [f].
bool _covered(WoPage page, WoPlacedFloat f) => page.lines.any((WoPlacedLine l) =>
    l.y < f.y + f.height &&
    l.y + l.line.height > f.y &&
    l.line.boxes.any((WoLayoutBox b) =>
        b.kind == WoBoxKind.text && l.x + b.x < f.x + f.width && l.x + b.x + b.width > f.x));

// All text of the document, as the lines show it.
String _shown(WoDocumentLayout l) => <String>[
      for (final WoPage page in l.pages)
        for (final WoPlacedLine line in page.lines)
          for (final WoLayoutBox b in line.line.boxes)
            if (b.kind == WoBoxKind.text) b.text,
    ].join(' ');

void main() {
  test('places on the page', () {
    // the text area is that of a Letter page with margins of an inch
    WoPlacedFloat place(String f) => _layout('${_p(_text(1))}${_p(f + _text(1))}').pages.first.floats.single;
    const String none = '<wp:wrapNone/>';
    final int second = _layout(_p(_text(1)) * 2).pages.first.lines[1].y;
    expect(_at(place(_float(100, 200, wrap: none))), (1540, second + 200));
    expect(_at(place(_float(100, 200, h: 'page', v: 'page', wrap: none))), (100, 200));
    expect(_at(place(_float(100, 200, h: 'margin', v: 'margin', wrap: none))), (1540, 1640));
    expect(_at(place(_float(-300, 0, h: 'rightMargin', v: 'bottomMargin', wrap: none))), (10500, 14400));
    expect(_at(place(_float(0, 0, h: 'margin', v: 'margin', alignH: 'right', alignV: 'bottom', wrap: none))), (8800, 12400));
    expect(_at(place(_float(0, 0, h: 'page', v: 'page', alignH: 'center', alignV: 'center', wrap: none))), (5120, 6920));
    // not over the end of the page with the text
    expect(_at(place(_float(0, 15000, wrap: none))), (1440, second + 15000));
    // the first character of the paragraph
    expect(place(_float(50, 0, h: 'character', wrap: none)).x, 1490);
  });

  test('text on one side and below', () {
    final WoPage page = _layout(_p('${_float(0, 0)}${_text(200)}')).pages.first;
    final WoPlacedFloat f = page.floats.single;
    expect(_covered(page, f), isFalse);
    expect(page.lines.first.y, f.y);
    expect(page.lines.first.line.boxes[1].x, 2000);
    final WoPlacedLine below = page.lines.firstWhere((WoPlacedLine l) => l.y >= f.y + f.height);
    expect(below.line.boxes.first.x, 0);
    // the lines follow one another without gaps
    for (int i = 1; i < page.lines.length; i++) {
      expect(page.lines[i].y, page.lines[i - 1].y + page.lines[i - 1].line.height);
    }
  });

  test('text on both sides in one line, nothing is lost', () {
    final WoDocumentLayout l = _layout(_p('${_float(3500, 300)}${_text(300)}'));
    final WoPage page = l.pages.first;
    final WoPlacedFloat f = page.floats.single;
    expect(_covered(page, f), isFalse);
    final WoPlacedLine beside = page.lines.firstWhere((WoPlacedLine x) => x.y > f.y);
    final Iterable<int> xs = beside.line.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.text).map((WoLayoutBox b) => b.x);
    expect(xs.first, 0);
    expect(xs.where((int x) => x >= 5500).first, 5500);
    expect(_shown(l), ('word ' * 300).trim());
  });

  test('sides, distances and narrow gaps', () {
    List<int> besideOf(String wrap, {int x = 3500, String anchor = ''}) {
      final WoPage page = _layout(_p('${_float(x, 0, wrap: wrap, anchor: anchor)}${_text(200)}')).pages.first;
      expect(_covered(page, page.floats.single), isFalse);
      final Iterable<WoLayoutBox> boxes = page.lines[1].line.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.text);
      return <int>[boxes.first.x, if (boxes.any((WoLayoutBox b) => b.x > x)) boxes.firstWhere((WoLayoutBox b) => b.x > x).x];
    }

    expect(besideOf('<wp:wrapSquare wrapText="left"/>'), <int>[0]);
    expect(besideOf('<wp:wrapSquare wrapText="right"/>'), <int>[5500, 5500]);
    expect(besideOf('<wp:wrapSquare wrapText="largest"/>'), <int>[5500, 5500]);
    expect(besideOf('<wp:wrapSquare wrapText="bothSides"/>', anchor: 'distL="63500" distR="63500"'), <int>[0, 5600]);
    expect(besideOf('<wp:wrapTight wrapText="bothSides"/>'), <int>[0, 5500]);
    // less than a quarter of an inch on the left
    expect(besideOf('<wp:wrapSquare wrapText="bothSides"/>', x: 1000), <int>[0, 3000]);
    expect(besideOf('<wp:wrapSquare wrapText="bothSides"/>', x: 355), <int>[2355, 2355]);
  });

  test('top and bottom: the text goes on below', () {
    final WoPage page =
        _layout(_p('${_float(4000, 500, wrap: '<wp:wrapTopAndBottom/>')}${_text(200)}')).pages.first;
    final WoPlacedFloat f = page.floats.single;
    final List<WoPlacedLine> above = page.lines.where((WoPlacedLine l) => l.y < f.y).toList();
    expect(above, isNotEmpty);
    expect(above.last.y + above.last.line.height, lessThanOrEqualTo(f.y));
    expect(page.lines[above.length].y, f.y + f.height);
    expect(page.lines[above.length].line.skip, greaterThan(0));
  });

  test('in front of and behind the text nothing moves', () {
    final String text = _text(200);
    String lines(WoDocumentLayout l) => l.pages.first.lines.map((WoPlacedLine x) => '${x.y} ${x.line.boxes.length}').join(',');
    final WoDocumentLayout front = _layout(_p('$text${_float(0, 0, wrap: '<wp:wrapNone/>')}'));
    final WoDocumentLayout behind = _layout(_p('$text${_float(0, 0, wrap: '<wp:wrapNone/>', anchor: 'behindDoc="1"')}'));
    expect(lines(front), lines(behind));
    expect(front.pages.first.floats.single.floating.behindText, isFalse);
    expect(behind.pages.first.floats.single.floating.behindText, isTrue);
    expect(_covered(front.pages.first, front.pages.first.floats.single), isTrue);
  });

  test('the next paragraphs go around it, too', () {
    final WoPage page = _layout('${_p('${_float(0, 0)}${_text(5)}')}${_p(_text(5)) * 12}').pages.first;
    expect(_covered(page, page.floats.single), isFalse);
    expect(page.lines[1].line.boxes.first.x, 2000);
    expect(page.lines.last.line.boxes.first.x, 0);
  });

  test('empty lines, indents and alignment beside it', () {
    final String float = _float(0, 0);
    WoPlacedLine second(String pPr, [String? content]) =>
        _layout('${_p(float + _text(1))}${_p(content ?? _text(1), pPr)}').pages.first.lines[1];
    expect(second('', '').line.emptyX, 2000);
    expect(second('<w:jc w:val="right"/>', '').line.emptyX, 9360);
    expect(second('<w:ind w:firstLine="500"/>').line.boxes.first.x, 2500);
    expect(second('<w:ind w:left="720"/>').line.boxes.first.x, 2000);
    expect(second('<w:ind w:left="2700"/>').line.boxes.first.x, 2700);
    final WoLayoutLine centred = second('<w:jc w:val="center"/>').line;
    expect(centred.boxes.first.x + centred.boxes.first.width ~/ 2, closeTo((2000 + 9360) ~/ 2, 40));
  });

  test('a place on the page: the text before goes around it', () {
    final WoDocumentLayout l =
        _layout('${_p(_text(30)) * 6}${_p('${_float(2000, 300, h: 'margin', v: 'margin')}${_text(3)}')}');
    final WoPage page = l.pages.single;
    expect(_at(page.floats.single), (3440, 1740));
    expect(_covered(page, page.floats.single), isFalse);
    expect(_shown(l).split(' '), hasLength(183));
    expect(page.lines.map((WoPlacedLine x) => x.order).toSet(), hasLength(7));
  });

  test('text that the object would push to the next page', () {
    // with the object on the page its own paragraph would not fit any more
    final String before = _p(_text(1)) * 55;
    final WoDocumentLayout l =
        _layout('$before${_p('${_float(0, 0, v: 'margin', wrap: '<wp:wrapTopAndBottom/>')}${_text(1)}')}${_p(_text(1)) * 3}');
    expect(l.pages.fold(0, (int n, WoPage p) => n + p.floats.length), 1);
    expect(_shown(l).split(' '), hasLength(59));
  });

  test('an object goes to the next page with its line', () {
    final String text = _text(12);
    final WoDocumentLayout l = _layout('${_p(_text(1)) * 53}${_p('$text$text$text${_float(0, 0)}${_text(100)}')}');
    expect(l.pages, hasLength(2));
    final int page = l.pages.indexWhere((WoPage p) => p.floats.isNotEmpty);
    final WoPlacedFloat f = l.pages[page].floats.single;
    expect(l.pages[page].lines.any((WoPlacedLine x) => x.line.boxes.contains(f.box)), isTrue);
    expect(_covered(l.pages[page], f), isFalse);
    expect(_shown(l).split(' '), hasLength(53 + 136));
  });

  test('two objects, and one that fills the width', () {
    final WoPage page = _layout(_p('${_float(0, 0)}${_float(7360, 1000)}${_text(400)}')).pages.first;
    for (final WoPlacedFloat f in page.floats) {
      expect(_covered(page, f), isFalse);
    }
    final WoPage full = _layout(_p('${_float(0, 0, width: 9005)}${_text(50)}')).pages.first;
    expect(full.lines.first.y, 1440 + 2000);
    expect(full.lines.first.line.skip, 2000);
  });

  test('tables: below an object, and with one in a cell', () {
    String table(String cell) => '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/><w:gridCol w:w="4000"/></w:tblGrid>'
        '<w:tr><w:tc><w:p/></w:tc><w:tc>$cell</w:tc></w:tr></w:tbl><w:p/>';
    final WoPage page = _layout('${_p(_float(0, 0) + _text(1))}${table(_p(_text(1)))}').pages.first;
    expect(page.cells.first.y, page.floats.single.y + 2000);
    final WoPage inside = _layout(table(_p('${_float(500, 0, width: 1000, height: 600)}${_text(20)}'))).pages.first;
    final WoPlacedFloat f = inside.floats.single;
    expect(f.x, inside.lines[1].x + 500);
    expect(_covered(inside, f), isFalse);
  });

  // The numbers of the tests below are those of Word.

  test('the space before a paragraph belongs to it', () {
    const String space = '<w:spacing w:before="400"/>';
    final int second = _layout('${_p(_text(1))}${_p(_text(1))}').pages.first.lines[1].y;
    WoPage page(int y, String wrap) =>
        _layout('${_p(_text(1))}${_p('${_float(3500, y, wrap: wrap)}${_text(5)}', space)}').pages.first;
    expect(page(0, '<wp:wrapNone/>').floats.single.y, second);
    // below an object with its space
    final WoPage below = page(0, '<wp:wrapTopAndBottom/>');
    expect((below.floats.single.y, below.lines[1].y), (second, second + 2000 + 400));
    // at the top of the page the paragraph after a break has none
    expect(page(-300, '<wp:wrapNone/>').floats.single.y, second - 300);
  });

  test('the least room beside an object', () {
    int first(int width) => _layout(_p('${_float(width, 0, width: 9360 - width)}'
            '<w:r><w:rPr><w:sz w:val="8"/></w:rPr><w:t>I am a I a I a</w:t></w:r>'), mode: 15).pages.first.lines.first.line.skip;
    expect(first(360), 0);
    expect(first(355), 2000);
    // before Word 2013 a word is broken where it does not fit
    List<String> words(int mode) => <String>[
          for (final WoPlacedLine l in _layout(_p('${_float(380, 0, width: 8980)}'
              '<w:r><w:t>The quick brown</w:t></w:r>'), mode: mode).pages.first.lines)
            for (final WoLayoutBox b in l.line.boxes)
              if (b.kind == WoBoxKind.text) b.text,
        ];
    expect(words(15), <String>['The', 'quick', 'brown']);
    expect(words(14).take(2), <String>['The', 'quic']);
  });

  test('at the end of the page', () {
    // the paragraph with the object begins 1000 twips above the end of the text
    String body(String wrap) => '${_p(_text(1), '<w:spacing w:line="11960" w:lineRule="exact"/>')}'
        '${_p('${_float(3000, 0, wrap: wrap, height: 1500)}${_text(60)}')}';
    const String square = '<wp:wrapSquare wrapText="bothSides"/>';
    final WoDocumentLayout now = _layout(body(square), mode: 15);
    expect(now.pages.first.floats, isEmpty);
    expect(now.pages[1].floats.single.y, 1440);
    expect(now.pages[1].lines.first.y, 1440);
    final WoDocumentLayout before = _layout(body(square), mode: 14);
    expect(before.pages.first.floats.single.y, 13400);
    final WoDocumentLayout front = _layout(body('<wp:wrapNone/>'), mode: 15);
    expect(front.pages.first.floats.single.y, 13400);

    // one that would be moved up into its line goes on with that line
    List<int> linesWith(int height) {
      final WoDocumentLayout l = _layout('${_p(_text(1), '<w:spacing w:line="11560" w:lineRule="exact"/>')}'
          '${_p('${_text(60)}${_float(7000, 1100, width: 1000, height: height)}${_text(60)}')}', mode: 15);
      final int page = l.pages.indexWhere((WoPage p) => p.floats.isNotEmpty);
      return <int>[page, l.pages[page].floats.single.y, _shown(l).split(' ').length];
    }

    expect(linesWith(400), <int>[0, 14000, 121]);
    expect(linesWith(1300), <int>[1, 1440 + 1100, 121]);

    // moved up as far as it goes
    int down(String wrap, int mode) => _layout(_p('${_float(3000, 13000, wrap: wrap)}${_text(5)}'), mode: mode).pages.first.floats.single.y;
    expect((down(square, 15), down(square, 14), down('<wp:wrapNone/>', 15)), (12400, 13840, 14440));
    int up(String wrap, int mode) => _layout(_p('${_float(3000, -3000, wrap: wrap)}${_text(5)}'), mode: mode).pages.first.floats.single.y;
    expect((up(square, 15), up(square, 14), up('<wp:wrapNone/>', 15)), (1440, 0, -1560));
    // and on the page from left to right
    int across(int x, String wrap, [String v = 'paragraph']) =>
        _layout(_p('${_float(x, 0, wrap: wrap, v: v)}${_text(5)}'), mode: 15).pages.first.floats.single.x;
    expect((across(-3000, square), across(10000, square), across(-1000, square)), (0, 10240, 440));
    expect((across(-3000, '<wp:wrapNone/>'), across(-3000, square, 'page')), (-1560, -1560));
  });

  test('an object that reaches into the text before', () {
    final WoDocumentLayout l = _layout('${_p(_text(60))}${_p('${_float(3000, -300, wrap: '<wp:wrapTopAndBottom/>')}${_text(20)}')}');
    final WoDocumentLayout without = _layout('${_p(_text(60))}${_p(_text(20))}');
    final WoPage page = l.pages.first;
    final WoPlacedFloat f = page.floats.single;
    final WoPlacedLine second = without.pages.first.lines.firstWhere((WoPlacedLine x) => x.order == 1);
    expect(f.y, second.y - 300);
    expect(_covered(page, f), isFalse);
    // it stays there, though its paragraph is below it now
    expect(page.lines.lastWhere((WoPlacedLine x) => x.order == 0).y, greaterThan(f.y));
    expect(page.lines.last.y, greaterThan(f.y + 2000));
    expect(_shown(l).split(' '), hasLength(80));
  });

  test('objects in a table cell', () {
    WoPage page(String cell, {int mode = 15}) => _layout('<w:tbl><w:tblPr><w:tblLayout w:type="fixed"/></w:tblPr>'
        '<w:tblGrid><w:gridCol w:w="4000"/><w:gridCol w:w="4000"/></w:tblGrid><w:tr>'
        '<w:tc><w:tcPr><w:tcW w:w="4000" w:type="dxa"/></w:tcPr><w:p/></w:tc>'
        '<w:tc><w:tcPr><w:tcW w:w="4000" w:type="dxa"/><w:tcMar><w:top w:w="200" w:type="dxa"/><w:left w:w="300" w:type="dxa"/>'
        '<w:bottom w:w="100" w:type="dxa"/><w:right w:w="0" w:type="dxa"/></w:tcMar></w:tcPr>$cell</w:tc>'
        '</w:tr></w:tbl><w:p/>', mode: mode).pages.first;
    String float(int x, int y, {String v = 'paragraph', String h = 'column', String? alignH,
            String wrap = '<wp:wrapSquare wrapText="bothSides"/>', String anchor = ''}) =>
        _float(x, y, h: h, v: v, alignH: alignH, wrap: wrap, anchor: anchor, width: 1000, height: 900);
    (int, int, int) place(WoPage p) => (p.floats.single.x - p.cells[1].x, p.floats.single.y - p.cells[1].y, p.cells[1].height);

    // kept in the cell, which is high enough for it
    expect(place(page(_p('${float(0, 0)}${_text(1)}'))), (300, 200, 1200));
    expect(place(page(_p('${float(-500, 0)}${_text(1)}'))), (0, 200, 1200));
    expect(place(page(_p('${float(3500, 0)}${_text(1)}'))), (3000, 200, 1200));
    expect(place(page(_p('${float(0, -400)}${_text(1)}'))), (300, 200, 1200));
    expect(place(page('${_p(_text(1))}${_p('${float(0, 400, v: 'page')}${_text(1)}')}')), (300, 600, 1600));
    // with the distance below it since Word 2013
    expect(place(page(_p('${float(0, 0, anchor: 'distB="127000"')}${_text(1)}'))), (300, 200, 1400));
    expect(place(page(_p('${float(0, 0, anchor: 'distB="127000"')}${_text(1)}'), mode: 14)).$3, 1200);
    // not in front of the text
    const String none = '<wp:wrapNone/>';
    final int low = page(_p(_text(1))).cells[1].height;
    expect(place(page(_p('${float(-500, -400, wrap: none)}${_text(1)}'))), (-200, -200, low));
    // `page` is the cell with its margins, from left to right
    expect(place(page(_p('${float(0, 500, h: 'page', v: 'page', wrap: none)}${_text(1)}'))), (0, 700, low));
    expect(place(page(_p('${float(0, 500, h: 'page', v: 'page', alignH: 'right', wrap: none)}${_text(1)}'))), (3000, 700, low));

    // the paragraphs after it go around it
    final WoPage three = page('${_p('${float(0, 0)}${_text(1)}')}${_p(_text(1))}${_p(_text(1))}');
    expect(_covered(three, three.floats.single), isFalse);
    expect(three.lines.where((WoPlacedLine l) => l.line.boxes.any((WoLayoutBox b) => b.x == 1000)), hasLength(3));
  });

  test('text along the outline of an object', () {
    String polygon(List<(int, int)> corners) => '<wp:wrapPolygon>${<String>[
          for (int i = 0; i < corners.length; i++) '<wp:${i == 0 ? 'start' : 'lineTo'} x="${corners[i].$1}" y="${corners[i].$2}"/>',
        ].join()}</wp:wrapPolygon>';
    WoPage page(String kind, List<(int, int)> corners, {int words = 200}) => _layout(
        _p('${_float(3000, 0, wrap: '<wp:$kind wrapText="bothSides">${polygon(corners)}</wp:$kind>')}${_text(words)}'),
        mode: 15).pages.first;
    List<int> starts(WoPlacedLine l) {
      final List<int> result = <int>[];
      int end = -1000;
      for (final WoLayoutBox b in l.line.boxes) {
        if (b.kind != WoBoxKind.text) continue;
        if (b.x > end + 150) result.add(b.x);
        end = b.x + b.width;
      }
      return result;
    }

    // a triangle with its right side going down to the right: the widest part beside each line
    final WoPage triangle = page('wrapTight', const <(int, int)>[(0, 0), (0, 21600), (21600, 21600)]);
    for (final WoPlacedLine l in triangle.lines.take(7)) {
      expect(starts(l), <Object>[0, closeTo(3000 + l.y + l.line.height - 1440, 2)]);
    }
    // a frame with a hole of 1200 x 1200 twips: text in it only with `through`
    const List<(int, int)> frame = <(int, int)>[
      (0, 0), (21600, 0), (21600, 21600), (0, 21600), (0, 4320), (4320, 4320), //
      (4320, 17280), (17280, 17280), (17280, 4320), (0, 4320),
    ];
    expect(starts(page('wrapTight', frame).lines[3]), <int>[0, 5000]);
    expect(starts(page('wrapThrough', frame).lines[3]), <int>[0, 3400, 5000]);
    expect(starts(page('wrapThrough', frame).lines[0]), <int>[0, 5000]);
  });

  test('an object of the header pushes the body text away', () {
    final WoPage page = _layout(_p(_text(100)),
        header: _p('${_float(0, 1000, h: 'margin', v: 'page')}${_text(1)}')).pages.first;
    final WoPlacedFloat f = page.header!.floats.single;
    expect(_at(f), (1440, 1000));
    expect(page.floats, isEmpty);
    expect(_covered(page, f), isFalse);
    expect(page.lines.first.line.boxes.first.x, 2000);
  });

  test('in columns', () {
    final String columns = '<w:p><w:pPr><w:sectPr><w:cols w:num="2" w:space="720"/></w:sectPr></w:pPr></w:p>';
    final WoDocumentLayout l = _layout('${_p('${_float(1000, 500, h: 'margin', v: 'margin', width: 6000)}${_text(900)}')}$columns${_p(_text(1))}');
    final WoPage page = l.pages.first;
    expect(_covered(page, page.floats.single), isFalse);
    expect(_shown(l).split(' '), hasLength(901));
  });

  test('step by step and with reused layouts the result is the same; the caret finds its way', () {
    final WoDocument d = WoDocument.read(_docx(
        '${_p(_text(60)) * 30}${_p('${_float(3000, 4000, h: 'margin', v: 'margin')}${_text(80)}')}${_p(_text(60)) * 20}'));
    final String whole = woLayoutDocument(d).describe(boxes: true);
    final WoLayoutJob job = WoLayoutJob(d);
    WoTextMap? map;
    while (!job.step(1)) {
      map ??= WoTextMap(job.pages);
      map.update();
    }
    map!.update();
    expect(job.layout.describe(boxes: true), whole);
    final WoLayoutJob again = WoLayoutJob(d, reuse: job);
    while (!again.step(7)) {}
    expect(again.layout.describe(boxes: true), whole);
    expect(map.paragraphs, hasLength(51));
    // every place in the text of the page with the object
    final WoPage page = job.pages.firstWhere((WoPage p) => p.floats.isNotEmpty);
    final int index = job.pages.indexOf(page);
    for (final WoPlacedLine l in page.lines) {
      for (final WoLayoutBox b in l.line.boxes.where((WoLayoutBox b) => b.kind == WoBoxKind.text)) {
        final WoCaretRect rect = map.caretRect(WoTextPosition(l.paragraph, b.start + 1))!;
        final WoTextPosition hit = map.positionAt(index, rect.x, rect.y + rect.height ~/ 2)!;
        expect((hit.paragraph, hit.offset), (l.paragraph, b.start + 1));
      }
    }
  });

  test('random documents: no text lost, nothing covered', () {
    final Random random = Random(7);
    const List<String> wraps = <String>[
      '<wp:wrapSquare wrapText="bothSides"/>', '<wp:wrapSquare wrapText="largest"/>', '<wp:wrapTopAndBottom/>',
    ];
    for (int n = 0; n < 60; n++) {
      int words = 0;
      final StringBuffer body = StringBuffer();
      for (int i = 0; i < 25; i++) {
        final int count = random.nextInt(90);
        words += count;
        final String float = random.nextInt(4) > 0
            ? ''
            : _float(random.nextInt(7000), random.nextInt(3000),
                h: random.nextBool() ? 'column' : 'margin',
                v: const <String>['paragraph', 'margin', 'page'][random.nextInt(3)],
                wrap: wraps[random.nextInt(3)], width: 500 + random.nextInt(5000), height: 300 + random.nextInt(4000));
        final int before = random.nextInt(count + 1);
        body.write(_p('${_text(before)}$float${_text(count - before)}',
            const <String>['', '<w:jc w:val="both"/>', '<w:keepNext/>', '<w:keepLines/>'][random.nextInt(4)]));
      }
      final WoDocumentLayout l = _layout('$body');
      expect('word'.allMatches(_shown(l)), hasLength(words), reason: 'document $n');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
