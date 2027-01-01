// The text in shapes: its place in the box, what does not fit, page numbers.

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'header_footer_test.dart' show Builder, ps;

const String _names = 'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"';
const String _line = '<w:pPr><w:spacing w:before="0" w:after="0" w:line="100" w:lineRule="exact"/></w:pPr>';

// A paragraph with a text box of 2000 x [h] twips without margins at the sides of the page.
String _box(String content, {int h = 1000, String anchor = 't'}) => '<w:p>$_line<w:r><w:drawing $_names>'
    '<wp:anchor><wp:extent cx="1270000" cy="${h * 635}"/><wp:wrapNone/><a:graphic><a:graphicData><wps:wsp><wps:spPr>'
    '<a:prstGeom prst="rect"/></wps:spPr><wps:txbx><w:txbxContent>$content</w:txbxContent></wps:txbx>'
    '<wps:bodyPr lIns="0" tIns="0" rIns="0" bIns="0" anchor="$anchor"/></wps:wsp></a:graphicData></a:graphic></wp:anchor>'
    '</w:drawing></w:r></w:p>';

String _lines(int count) => <String>[for (int i = 1; i <= count; i++) '<w:p>$_line<w:r><w:t>b$i</w:t></w:r></w:p>'].join();

WoDocumentLayout _layout(Builder b) => woLayoutDocument(WoDocument.read(b.build()));

WoPlacedContent _text(WoPlacedContent content) => content.shapes.single.shapeTexts.single.content;

void main() {
  test('the text stands at the top, in the middle or at the bottom', () {
    for (final (String anchor, int first) in <(String, int)>[('t', 0), ('ctr', 400), ('b', 800)]) {
      final Builder b = Builder();
      b.body = '${_box(_lines(2), anchor: anchor)}${b.sect()}';
      final WoPlacedContent text = _text(_layout(b).pages.single);
      expect(text.lines.map((WoPlacedLine l) => l.y), <int>[first, first + 100], reason: anchor);
    }
  });

  test('lines that do not fit are not shown', () {
    final Builder b = Builder();
    b.body = '${_box(_lines(9), h: 350)}${b.sect()}';
    expect(_text(_layout(b).pages.single).lines, hasLength(3));
  });

  test('tables, and boxes in boxes', () {
    final Builder b = Builder();
    b.body = '${_box('<w:tbl><w:tblGrid><w:gridCol w:w="900"/></w:tblGrid><w:tr><w:tc>${_lines(1)}</w:tc></w:tr></w:tbl>'
        '${_box(_lines(1))}')}${b.sect()}';
    final WoPage page = _layout(b).pages.single;
    expect(_text(page).cells, hasLength(1));
    expect(page.withShapeTexts, hasLength(3));
  });

  test('a page number in a text box of the footer is that of its page', () {
    final Builder b = Builder();
    final String footer = _box('<w:p>$_line<w:r><w:t xml:space="preserve">Page </w:t></w:r><w:fldSimple w:instr=" PAGE ">'
        '<w:r><w:t>9</w:t></w:r></w:fldSimple></w:p>');
    b.body = '${ps('a', 25)}${b.sect(parts: <String, String>{'fd': footer})}';
    final List<WoPage> pages = _layout(b).pages;
    expect(pages, hasLength(2));
    String shown(WoPage page) => _text(page.contents.firstWhere((WoPlacedContent c) => c.shapes.isNotEmpty))
        .lines.single.line.boxes.map((WoLayoutBox x) => x.text).join();
    expect(pages.map(shown), <String>['Page1', 'Page2']);
  });
}
