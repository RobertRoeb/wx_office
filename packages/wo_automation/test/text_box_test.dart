// The commands for programs in text boxes.

import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

// A document with the text "ab", a text box with the paragraphs of [texts] and "cd".
WoDocument _withTextBox(List<String> texts) {
  final WoDocument d = WoDocument.blank();
  d.apply(WoInsertText(d.paragraphs.first, 0, 'ab#cd'));
  final WoDocxPackage package = WoDocxPackage.read(d.save());
  final String content = <String>[
    for (final String t in texts) '<w:p><w:r><w:t>$t</w:t></w:r></w:p>',
  ].join();
  const String shape = 'http://schemas.microsoft.com/office/word/2010/wordprocessingShape';
  const String a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
  const String wp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
  const String ext = 'cx="2540000" cy="635000"';
  final String xml = utf8.decode(package.bytesOf('word/document.xml')!).replaceFirst(
      '#',
      '</w:t></w:r><w:r><w:drawing><wp:inline xmlns:wp="$wp"><wp:extent $ext/><a:graphic xmlns:a="$a">'
          '<a:graphicData uri="$shape"><wps:wsp xmlns:wps="$shape"><wps:spPr><a:xfrm rot="0"><a:off x="0" y="0"/><a:ext $ext/></a:xfrm>'
          '<a:prstGeom prst="rect"/></wps:spPr><wps:txbx><w:txbxContent>$content</w:txbxContent></wps:txbx>'
          '<wps:bodyPr></wps:bodyPr></wps:wsp></a:graphicData></a:graphic></wp:inline></w:drawing></w:r><w:r><w:t>');
  package.setBytes('word/document.xml', utf8.encode(xml));
  return WoDocument.read(package.save());
}
void main() {
  test('text boxes are read, searched and changed', () async {
    final WoDocument d = _withTextBox(<String>['one', 'two']);
    final WoCommandRegistry registry = WoCommandRegistry()..addAll(woDocumentCommands(WoHistoryHost(WoHistory(d))));
    Future<Map<String, Object?>> call(String id, Map<String, Object?> json) async {
      final WoCommandResult result = await registry.call(id, json, grant: WoGrant.edit);
      expect(result.isOk, isTrue, reason: '$id: ${result.message}');
      return result.data;
    }

    List<Map<String, Object?>> read(Map<String, Object?> data) =>
        (data['paragraphs']! as List<Object?>).cast<Map<String, Object?>>();
    expect(read(await call('doc.read', <String, Object?>{})), hasLength(1));
    final List<Map<String, Object?>> inside = read(await call('doc.read', <String, Object?>{'part': 'textBoxes'}));
    expect(inside.map((Map<String, Object?> p) => p['text']), <String>['one', 'two']);
    await call('doc.insert_text', <String, Object?>{'paragraph': inside[1]['paragraph'], 'text': ' more'});
    expect((await call('doc.replace_all', <String, Object?>{'text': 'o', 'replacement': '0'}))['count'], 3);
    expect(read(await call('doc.read', <String, Object?>{'part': 'textBoxes'})).map((Map<String, Object?> p) => p['text']),
        <String>['0ne', 'tw0 m0re']);
  });

  test('the selection in a text box stays on its text', () {
    final WoDocument d = _withTextBox(<String>['one', 'two']);
    List<WoParagraph> all() => d.withTextBoxes(d.paragraphs).toList();
    final WoTextPoint at = (paragraph: all()[2], offset: 1);
    final WoKeptSelection kept = WoKeptSelection(d, (anchor: at, caret: at));
    // (this replaces the paragraph with the text box)
    d.apply(WoInsertText(d.paragraphs.first, 0, 'x'));
    expect(kept.restore().caret, (paragraph: all()[2], offset: 1));
  });
}
