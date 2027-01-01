// The caret in text boxes: places, text that is turned, what does not fit, and
// shapes that are as high as their text.

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'header_footer_test.dart' show Builder, p, pf, run;

const String _names = 'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"';

// A shape of 2000 x [h] twips in the line, without margins.
String _shape(String content, {int h = 400, int turned = 0, String fit = ''}) => '<w:r><w:drawing $_names>'
    '<wp:inline><wp:extent cx="1270000" cy="${h * 635}"/><a:graphic><a:graphicData><wps:wsp><wps:spPr>'
    '<a:xfrm rot="${turned * 60000}"><a:off x="0" y="0"/><a:ext cx="1270000" cy="${h * 635}"/></a:xfrm>'
    '<a:prstGeom prst="rect"/></wps:spPr><wps:txbx><w:txbxContent>$content</w:txbxContent></wps:txbx>'
    '<wps:bodyPr lIns="0" tIns="0" rIns="0" bIns="0">$fit</wps:bodyPr></wps:wsp></a:graphicData></a:graphic></wp:inline>'
    '</w:drawing></w:r>';

const String _auto = '<w:spacing w:before="0" w:after="0"/>';

WoDocument _document(String paragraph, {Map<String, String> parts = const <String, String>{}}) {
  final Builder b = Builder();
  b.body = '$paragraph${p('end')}${b.sect(parts: parts)}';
  return WoDocument.read(b.build());
}

String _host(String shape, [String before = '']) =>
    '<w:p><w:pPr>$_auto</w:pPr>${before.isEmpty ? '' : run(before)}$shape</w:p>';

WoPlacedTextBox _box(WoDocument d) => woLayoutDocument(d).pages.first.textBoxes().single;

WoTextMap _map(WoDocument d) {
  final List<WoPage> pages = woLayoutDocument(d).pages;
  return WoTextMap.textBox(pages, 0, pages.first.textBoxes().single);
}

void main() {
  test('the caret on the page', () {
    final WoDocument d = _document(_host(_shape(p('one') + p('two')), 'ab'));
    final WoTextMap body = WoTextMap(woLayoutDocument(d).pages);
    final WoTextMap map = _map(d);
    final int left = body.caretRect(WoTextPosition(d.paragraphs.first, 2))!.x;
    final WoCaretRect rect = map.caretRect(map.start!)!;
    expect((rect.page, rect.x), (0, left));
    expect(map.story!.lines.map((WoPlacedLine l) => l.y), <int>[500, 600]);
    expect(map.paragraphs.map((WoParagraph p) => p.text), <String>['one', 'two']);
    expect(map.contains(d.paragraphs.first), isFalse);
    final WoTextPosition second = map.positionAt(0, left + 1900, 650)!;
    expect((second.paragraph.text, second.offset), ('two', 3));
    expect(map.caretRect(second)!.y, rect.y + 100);
  });

  test('only the shape is the text box', () {
    final WoPlacedTextBox box = _box(_document(_host(_shape(p('one')))));
    expect((box.x, box.y), (2000, 700));
    expect(box.contains(1010, 510), isTrue);
    expect(box.contains(2990, 890), isTrue);
    expect(box.contains(3010, 890), isFalse);
    expect(box.contains(1010, 910), isFalse);
  });

  test('text that is turned', () {
    final WoDocument d = _document(_host(_shape(p('one'), h: 1000, turned: 90)));
    final WoPlacedTextBox box = _box(d);
    expect(box.rotation, 90);
    final WoTextMap map = _map(d);
    final WoCaretRect rect = map.caretRect(map.start!)!;
    // the text begins at the top right corner and runs down
    final ({int x, int y}) shown = box.toPage(rect.x, rect.y);
    final ({int x, int y}) corner = box.toPage(rect.x, box.content.lines.first.y);
    expect((corner.x - box.x).round(), 500);
    expect((corner.y - box.y).round(), -1000);
    expect(box.toText(shown.x, shown.y), (x: rect.x, y: rect.y));
    expect(box.contains(corner.x - 10, corner.y + 10), isTrue);
    expect(box.contains((box.x - 900).round(), box.y.round()), isFalse);
  });

  test('what does not fit can be edited', () {
    final WoDocument d = _document(_host(_shape(p('a') * 9)));
    final WoPlacedTextBox box = _box(d);
    expect(box.text.content.lines, hasLength(4));
    expect(box.text.whole.lines, hasLength(9));
    expect(box.text.height, 900);
    final WoTextMap map = _map(d);
    expect(map.caretRect(map.end!)!.y, map.caretRect(map.start!)!.y + 800);
  });

  test('text boxes in headers', () {
    final WoDocument d = _document(p('x'), parts: <String, String>{'hd': _host(_shape(p('head')))});
    final WoPage page = woLayoutDocument(d).pages.first;
    expect(page.textBoxes(), isEmpty);
    expect(page.header!.textBoxes().single.content.lines.single.paragraph.text, 'head');
  });

  test('the layout follows an edit in the text box only', () {
    final WoDocument d = _document(_host(_shape(p('one'))));
    final WoLayoutJob before = WoLayoutJob(d)..step(1000);
    d.apply(WoInsertText(before.pages.single.textBoxes().single.content.lines.single.paragraph, 0, 'x'));
    final WoLayoutJob after = WoLayoutJob(d, reuse: before)..step(1000);
    expect(after.pages.single.textBoxes().single.content.lines.single.paragraph.text, 'xone');
  });

  test('a shape as high as its text grows and shrinks', () {
    final WoDocument d = _document(_host(_shape(p('one'), h: 100, fit: '<a:spAutoFit/>')));
    final WoHistory h = WoHistory(d)..followUp = (WoTextPoint caret) => woFitTextBox(d, caret);
    final WoParagraph one = _box(d).content.lines.single.paragraph;
    WoTextPoint caret = h.apply(WoInsertText(one, 3, '!')).caret;
    expect(_box(d).area.height, 100);
    caret = h.apply(WoSplitParagraph(caret.paragraph, 2)).caret;
    expect(_box(d).area.height, 200);
    expect(_box(d).text.content.lines, hasLength(2));
    h.undo();
    expect(_box(d).area.height, 100);
    h.redo();
    expect(_box(d).area.height, 200);
    expect(woFitTextBox(d, (paragraph: d.paragraphs.first, offset: 0)), isNull);
  });

  test('page numbers in a text box do not stop the caret', () {
    final WoDocument d = _document(pf(_shape(p('one'))));
    expect(_map(d).end!.offset, 3);
  });
}
