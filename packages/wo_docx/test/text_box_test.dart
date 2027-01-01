// Editing the text in text boxes: positions, the copy for older programs, undo,
// lists, and shapes that are as high as their text.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _names = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape" '
    'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" '
    'xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:v="urn:schemas-microsoft-com:vml"';
const String _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

Uint8List _file(String body, {String numbering = ''}) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  const String rels = '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '$rels<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/_rels/document.xml.rels', '$rels<Relationship Id="n" Type="$_rel/numbering" Target="numbering.xml"/></Relationships>');
  add('word/numbering.xml', '<w:numbering $_names>$numbering</w:numbering>');
  add('word/document.xml', '<w:document $_names><w:body>$body</w:body></w:document>');
  return ZipEncoder().encodeBytes(archive);
}

String _p(String text, {String pPr = '', String id = ''}) =>
    '<w:p${id.isEmpty ? '' : ' w14:paraId="$id"'}>$pPr<w:r><w:t xml:space="preserve">$text</w:t></w:r></w:p>';

// A text box as Word writes it, with the copy for older programs.
String _box(String content, {String body = '', String xfrm = ''}) =>
    '<w:r><mc:AlternateContent><mc:Choice Requires="wps"><w:drawing><wp:inline><wp:extent cx="1270000" cy="635000"/>'
    '<a:graphic><a:graphicData><wps:wsp><wps:spPr><a:xfrm$xfrm><a:off x="0" y="0"/><a:ext cx="1270000" cy="635000"/></a:xfrm>'
    '<a:prstGeom prst="rect"/></wps:spPr><wps:txbx><w:txbxContent>$content</w:txbxContent></wps:txbx><wps:bodyPr>$body</wps:bodyPr>'
    '</wps:wsp></a:graphicData></a:graphic></wp:inline></w:drawing></mc:Choice><mc:Fallback><w:pict>'
    '<v:shape style="width:100pt;height:50pt;z-index:1"><v:textbox><w:txbxContent>$content</w:txbxContent></v:textbox></v:shape>'
    '</w:pict></mc:Fallback></mc:AlternateContent></w:r>';

String _host(String boxes) => '<w:p><w:r><w:t>ab</w:t></w:r>$boxes<w:r><w:t>cd</w:t></w:r></w:p>';

String _xml(WoDocument d) => utf8.decode(WoDocxPackage.read(d.save()).bytesOf('word/document.xml')!);

List<WoParagraph> _inBoxes(WoDocument d) =>
    d.withTextBoxes(d.paragraphs).where((WoParagraph p) => d.textBoxOf(p) != null).toList();

// The texts of the boxes in the file, the shown and the other ones.
List<String> _written(WoDocument d) => <String>[
      for (final RegExpMatch m in RegExp(r'<w:txbxContent>(.*?)</w:txbxContent>', dotAll: true).allMatches(_xml(d)))
        m[1]!.replaceAll('</w:p>', '|').replaceAll(RegExp('<[^>]*>'), ''),
    ];

void main() {
  test('where the text of a text box is', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('one') + _p('two')) + _box(_p('three'))) + _p('end')));
    expect(d.paragraphs, hasLength(2));
    final List<WoParagraph> inside = _inBoxes(d);
    expect(inside.map((WoParagraph p) => p.text), <String>['one', 'two', 'three']);
    expect(d.textBoxOf(inside[0]), d.textBoxOf(inside[1]));
    expect(d.textBoxOf(inside[0]), isNot(d.textBoxOf(inside[2])));
    expect(d.textBoxOf(d.paragraphs.first), isNull);
    expect(d.shapeOf(d.textBoxOf(inside[1])!), (paragraph: d.paragraphs.first, offset: 2));
    expect(d.shapeOf(d.textBoxOf(inside[2])!), (paragraph: d.paragraphs.first, offset: 3));
  });

  test('edits change both copies, and undo brings both back', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('one')) + _box(_p('two')))));
    d.ensureParaIds();
    final String before = _xml(d);
    final WoHistory h = WoHistory(d);
    final WoParagraph host = d.paragraphs.first;
    final int version = host.contentVersion;
    WoTextPoint caret = h.apply(WoInsertText(_inBoxes(d)[1], 3, ' more')).caret;
    expect(_written(d), <String>['one|', 'one|', 'two more|', 'two more|']);
    expect(d.paragraphs.first, host);
    expect(host.contentVersion, isNot(version));
    caret = h.apply(WoSplitParagraph(caret.paragraph, 3)).caret;
    expect(d.textBoxOf(caret.paragraph), isNotNull);
    expect(_written(d).sublist(2), <String>['two| more|', 'two| more|']);
    final String after = _xml(d);
    while (h.canUndo) {
      h.undo();
    }
    expect(_xml(d), before);
    while (h.canRedo) {
      h.redo();
    }
    expect(_xml(d), after);
  });

  test('typing is one step', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('x')))));
    final WoHistory h = WoHistory(d)..followUp = (WoTextPoint caret) => WoFitTextBox(caret, 2000 + caret.offset);
    final WoDocument fitted = WoDocument.read(_file(_host(_box(_p('x'), body: '<a:spAutoFit/>'))));
    final WoHistory f = WoHistory(fitted)..followUp = (WoTextPoint caret) => WoFitTextBox(caret, 2000 + caret.offset);
    h.followUp = null;
    for (final (WoDocument document, WoHistory history) in <(WoDocument, WoHistory)>[(d, h), (fitted, f)]) {
      WoTextPoint caret = (paragraph: _inBoxes(document).first, offset: 1);
      for (final String c in <String>['a', 'b', 'c']) {
        caret = history.transact('Typing', () => history.apply(WoInsertText(caret.paragraph, caret.offset, c)).caret,
            selection: (anchor: caret, caret: caret), mergeKey: 'type');
      }
      expect(caret.paragraph.text, 'xabc');
      history.undo();
      expect(_written(document), <String>['x|', 'x|']);
      expect(history.canUndo, isFalse);
    }
  });

  test('a shape that is as high as its text', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('x'), body: '<a:spAutoFit/>'))));
    final WoParagraph p = _inBoxes(d).first;
    expect(d.fittedHeightOf(d.textBoxOf(p)!), 1000);
    d.ensureParaIds();
    final String before = _xml(d);
    final WoHistory h = WoHistory(d)..apply(WoFitTextBox((paragraph: p, offset: 0), 1500));
    final String xml = _xml(d);
    expect(xml, contains('<wp:extent cx="1270000" cy="952500"/>'));
    expect(xml, contains('<a:ext cx="1270000" cy="952500"/>'));
    expect(xml, contains('style="width:100pt;height:75pt;z-index:1"'));
    expect(d.fittedHeightOf(d.textBoxOf(p)!), 1500);
    h.undo();
    expect(_xml(d), before);
  });

  test('how high a shape is for its text', () {
    // (without a line; margins of 72 twips above and below)
    final String file = _host(_box(_p('x'), body: '<a:spAutoFit/>'));
    int? height(String xml, int text) {
      final WoDocument d = WoDocument.read(_file(xml));
      return d.fittedHeightFor(d.textBoxOf(_inBoxes(d).first)!, text);
    }

    expect(height(file, 1000), 1144);
    expect(height(file.replaceAll('<a:prstGeom prst="rect"/>', '<a:prstGeom prst="rect"/><a:ln w="38100"><a:solidFill>'
        '<a:srgbClr val="000000"/></a:solidFill></a:ln>'), 1000), 1204);
    expect(height(file.replaceAll('"rect"', '"ellipse"'), 1000), closeTo(1144 / 0.7071, 2));
    expect(height(file, 30000), 30144);
  });

  test('other shapes keep their height', () {
    for (final (String body, String xfrm) in <(String, String)>[('', ''), ('<a:noAutofit/>', ''), ('<a:spAutoFit/>', ' rot="5400000"')]) {
      final WoDocument d = WoDocument.read(_file(_host(_box(_p('x'), body: body, xfrm: xfrm))));
      final WoParagraph p = _inBoxes(d).first;
      expect(d.fittedHeightOf(d.textBoxOf(p)!), isNull);
      expect(() => d.apply(WoFitTextBox((paragraph: p, offset: 0), 1500)), throwsA(isA<WoDocxException>()));
    }
  });

  test('lists are counted in every text box for itself', () {
    const String list = '<w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>';
    final WoDocument d = WoDocument.read(_file(
        '${_p('a', pPr: list)}${_host(_box(_p('b', pPr: list) + _p('c', pPr: list)) + _box(_p('d', pPr: list)))}${_p('e', pPr: list)}',
        numbering: '<w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/>'
            '<w:lvlText w:val="%1."/></w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'));
    String? label(WoParagraph p) => d.listLabel(p)?.text;
    expect(_inBoxes(d).map(label), <String>['1.', '2.', '1.']);
    expect(d.paragraphs.map(label), <String?>['1.', null, '2.']);
    d.apply(WoSplitParagraph(_inBoxes(d).first, 0));
    expect(_inBoxes(d).map(label), <String>['1.', '2.', '3.', '1.']);
  });

  test('tracked changes in a text box', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('one')))))..editorName = 'A';
    d.apply(WoSetTracking(true, caret: (paragraph: _inBoxes(d).first, offset: 0)));
    d.apply(WoInsertText(_inBoxes(d).first, 3, ' new'));
    expect(RegExp('<w:ins ').allMatches(_xml(d)), hasLength(2));
    expect(_written(d), <String>['one new|', 'one new|']);
    final WoTrackedChange change = d.trackedChanges.single;
    expect((change.start.paragraph, change.start.offset, change.end.offset), (_inBoxes(d).first, 3, 7));
    final String before = _xml(d);
    for (final (bool accept, String text) in <(bool, String)>[(false, 'one|'), (true, 'one new|')]) {
      final WoChange done = d.apply(WoResolveChanges(d.trackedChanges, change.start, accept: accept));
      expect(_written(d), <String>[text, text]);
      expect(_xml(d), isNot(contains('<w:ins ')));
      expect(done.caret, (paragraph: _inBoxes(d).first, offset: 3));
      done.undo();
      expect(_xml(d), before);
    }
  });

  test('a new paragraph in a text box is rejected', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('one')))))..editorName = 'A';
    d.apply(WoSetTracking(true, caret: (paragraph: _inBoxes(d).first, offset: 0)));
    d.apply(WoSplitParagraph(_inBoxes(d).first, 1));
    expect(_written(d), <String>['o|ne|', 'o|ne|']);
    final WoChange done = d.apply(WoResolveChanges(d.trackedChanges, (paragraph: _inBoxes(d)[1], offset: 0), accept: false));
    expect(_written(d), <String>['one|', 'one|']);
    expect(d.textBoxOf(done.caret.paragraph), isNotNull);
  });

  test('a paragraph that is no longer in the document', () {
    final WoDocument d = WoDocument.read(_file(_host(_box(_p('one')))));
    final WoParagraph inside = _inBoxes(d).first;
    expect(d.hasParagraph(inside), isTrue);
    d.apply(WoInsertText(d.paragraphs.first, 0, 'x'));
    expect(d.hasParagraph(inside), isFalse);
    expect(d.hasParagraph(_inBoxes(d).first), isTrue);
  });
}
