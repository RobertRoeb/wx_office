// Editing text boxes in the document view: clicks, keys, the way out, undo,
// finding. Needs the Flutter port.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/src/window/document_session.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxMainFrame()..show();
    return true;
  }
}

// A document with the text "ab", a text box with the paragraphs of [texts] and "cd".
WoDocument _withTextBox(List<String> texts, {String fit = '', int rotation = 0}) {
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
          '<a:graphicData uri="$shape"><wps:wsp xmlns:wps="$shape"><wps:spPr><a:xfrm rot="${rotation * 60000}"><a:off x="0" y="0"/><a:ext $ext/></a:xfrm>'
          '<a:prstGeom prst="rect"/></wps:spPr><wps:txbx><w:txbxContent>$content</w:txbxContent></wps:txbx>'
          '<wps:bodyPr>$fit</wps:bodyPr></wps:wsp></a:graphicData></a:graphic></wp:inline></w:drawing></w:r><w:r><w:t>');
  package.setBytes('word/document.xml', utf8.encode(xml));
  return WoDocument.read(package.save());
}
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a text box is edited', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_text_box_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    _App().run();
    await settle();
    Future<WoDocument> show(WoDocument document) async {
      _frame.setDocument(WoDocumentSession.recovered(document, 'box'));
      _frame.commands.executeById('view.zoom_100');
      await settle();
      return document;
    }

    final RenderBox view = find
        .byType(CustomPaint)
        .evaluate()
        .firstWhere((Element e) => switch ((e.widget as CustomPaint).painter) {
              final WxCustomPainter p => p.window is WxDocumentView,
              _ => false,
            })
        .renderObject! as RenderBox;
    // a click at the place ([x], [y]) of the first page, in twips
    Future<void> click(WoDocument d, num x, num y) async {
      final double left = ((view.size.width - woLayoutDocument(d).pages.first.width / 15) / 2).floorToDouble();
      await tester.tapAt(view.localToGlobal(Offset.zero) + Offset(left + x / 15, 20 + y / 15),
          kind: ui.PointerDeviceKind.mouse);
      await settle();
    }

    bool isBold(WoParagraph p) => p.document.formats.runFormat(p, p.runs.first).bold;
    WoPlacedTextBox boxOf(WoDocument d) => woLayoutDocument(d).pages.first.textBoxes().single;
    List<String> texts(WoDocument d) => <String>[for (final WoPlacedLine l in boxOf(d).text.whole.lines) l.paragraph.text];
    Future<void> type(String id, Map<String, Object?> params) async {
      _frame.commands.executeById(id, params);
      await settle();
    }

    WoDocument d = await show(_withTextBox(<String>['one', 'two'], fit: '<a:spAutoFit/>'));
    expect(_frame.state.inTextBox, isFalse);
    WoPlacedLine line = boxOf(d).content.lines.last;
    await click(d, line.x + 1500, line.y + line.line.height / 2);
    expect(_frame.state.inTextBox, isTrue);
    expect(_frame.state.inBody, isFalse);
    expect((_frame.selection!.caret.paragraph.text, _frame.selection!.caret.offset), ('two', 3));

    // select all: only the text of the text box
    await type('edit.select_all', <String, Object?>{});
    expect((_frame.selection!.anchor.paragraph.text, _frame.selection!.caret.paragraph.text), ('one', 'two'));
    await type('format.bold', <String, Object?>{});
    expect(isBold(boxOf(d).content.lines.first.paragraph), isTrue);
    expect(isBold(d.paragraphs.first), isFalse);

    // Return and keys; the shape grows with its text, in the same step
    line = boxOf(d).content.lines.last;
    await click(d, line.x + 1500, line.y + line.line.height / 2);
    final double height = boxOf(d).area.height;
    for (int i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle();
    }
    expect(texts(d), <String>['one', 'two', '', '', '']);
    expect(_frame.state.inTextBox, isTrue);
    expect(boxOf(d).area.height, greaterThan(height));
    expect(boxOf(d).text.content.lines, hasLength(5));
    while (_frame.document.history.canUndo) {
      await type('edit.undo', <String, Object?>{});
    }
    expect(texts(d), <String>['one', 'two']);
    expect(d.fittedHeightOf(d.textBoxOf(boxOf(d).content.lines.first.paragraph)!), 1000);

    // Esc goes behind the shape, in the text around it
    expect(_frame.state.inTextBox, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle();
    expect(_frame.state.inTextBox, isFalse);
    expect((_frame.selection!.caret.paragraph, _frame.selection!.caret.offset), (d.paragraphs.first, 3));

    // redo shows the place again; a click beside it goes back to the text
    await type('edit.redo', <String, Object?>{});
    expect(_frame.state.inTextBox, isTrue);
    final WoPlacedLine host = woLayoutDocument(d).pages.first.lines.first;
    await click(d, host.x + 20, host.y + host.line.baseline - 60);
    expect(_frame.state.inTextBox, isFalse);
    expect((_frame.selection!.caret.paragraph, _frame.selection!.caret.offset), (d.paragraphs.first, 0));

    // selecting by a program goes into it
    final WoTextPoint two = (paragraph: boxOf(d).content.lines.last.paragraph, offset: 1);
    _frame.select((anchor: two, caret: two));
    await settle();
    expect(_frame.state.inTextBox, isTrue);
    expect(_frame.selection!.caret.paragraph.text, 'two');

    // turned by 90 degrees: the text runs down
    d = await show(_withTextBox(<String>['one', 'two'], rotation: 90));
    expect(_frame.state.inTextBox, isFalse);
    final WoPlacedTextBox box = boxOf(d);
    line = box.content.lines.first;
    final ({int x, int y}) at = box.toPage(line.x + 1500, line.y + line.line.height / 2);
    await click(d, at.x, at.y);
    expect((_frame.selection!.caret.paragraph.text, _frame.selection!.caret.offset), ('one', 3));

    // (its timers end with it)
    _frame.close(true);
  });
}
