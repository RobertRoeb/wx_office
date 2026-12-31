// A drawing of a document is made and edited in the drawing program and put back. Needs the
// Flutter port.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_draw/wo_draw.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    WxStartFrame.showStart();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('drawn in the drawing program', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_edit_drawing_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    _App().run();
    await settle();
    final WxMainFrame frame = WxMainFrame()..show();
    await settle();
    expect(frame.commands.find('insert.drawing')!.isEnabled, isFalse, reason: 'no drawing program');
    late WxDrawFrame draw;
    int opened = 0;
    woEditDrawing = (WoEmbeddedImage drawing) async {
      opened++;
      final WoImageEditor editor = await WxDrawFrame.openEmbedded(drawing);
      draw = editor as WxDrawFrame;
      return editor;
    };
    woEditImage = (WoEmbeddedImage image) async => fail('the paint program');

    final WoDocument d = frame.document.document;
    final WoHistory history = frame.document.history;
    // waits until the drawing has been put into the document
    Future<void> save(String command) async {
      draw.commands.executeById(command);
      for (int i = 0; i < 40 && !draw.isBeingDeleted() && draw.history.isModified; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle();
    }

    void rectangle(String fill) => draw.history.apply(WoInsertElements(<WoDrawingElement>[
        WoDrawingElement('rect', attributes: <String, String>{'x': '0', 'y': '0', 'width': '240', 'height': '320', 'fill': fill})]));
    WoPicture picture() =>
        d.pictureAt(d.paragraphs.first, d.paragraphs.first.text.indexOf(woObjectCharacter))!;
    String svg() => utf8.decode(d.package.bytesOf(picture().svgPart!)!);

    history.apply(WoInsertText(d.paragraphs.first, 0, 'abc'));
    frame.select((anchor: (paragraph: d.paragraphs.first, offset: 1), caret: (paragraph: d.paragraphs.first, offset: 2)));
    await settle();

    // closed without drawing anything: the document stays as it was
    frame.commands.executeById('insert.drawing');
    await settle();
    await save('file.save_and_close');
    expect((opened, draw.isBeingDeleted(), d.paragraphs.first.text), (1, true, 'abc'));

    // a new drawing, saved twice at once: it is there once
    frame.commands.executeById('insert.drawing');
    await settle();
    expect((draw.history.drawing.width, draw.history.drawing.height), (480, 320));
    expect(draw.commands.find('file.new')!.isEnabled, isFalse);
    expect(draw.commands.find('file.open')!.isEnabled, isFalse);
    rectangle('#ff0000');
    draw.commands.executeById('file.save');
    await save('file.save');
    expect(draw.history.isModified, isFalse);
    expect(d.paragraphs.first.text, 'ab${woObjectCharacter}c', reason: 'the selected text stays');
    expect(svg(), contains('#ff0000'));
    final WoImage image = WoImage.readPng(d.package.bytesOf(picture().part)!);
    expect((image.width, image.height), (1920, 1280));
    expect(image.pixel(300, 300), const WoColour(255, 0, 0));
    expect(image.pixels[(300 * 1920 + 1500) * 4 + 3], 0, reason: 'transparent');
    final WoObject o = d.objectAt(d.paragraphs.first, 2)!;
    expect((o.width, o.height), (7200, 4800));

    // saved again: another step, which is undone alone
    rectangle('#00ff00');
    await save('file.save');
    expect(svg(), contains('#00ff00'));
    history.undo();
    expect((svg().contains('#ff0000'), svg().contains('#00ff00')), (true, false));
    history.undo();
    expect(d.paragraphs.first.text, 'abc');
    // it is gone: the drawing stays in its window
    rectangle('#0000ff');
    draw.commands.executeById('file.save');
    await settle();
    expect(find.textContaining('not in the document any more'), findsOneWidget);
    expect(draw.history.isModified, isTrue);
    await tester.tap(find.text('Ok').last);
    await settle();
    history.redo();
    await save('file.save_and_close');
    expect(draw.isBeingDeleted(), isTrue);
    expect(svg(), contains('#0000ff'));

    // the picture opened again, for a file as a double click does; made wider
    frame.select((anchor: (paragraph: d.paragraphs.first, offset: 2), caret: (paragraph: d.paragraphs.first, offset: 3)));
    await settle();
    frame.commands.executeById('picture.edit');
    await settle();
    frame.commands.executeById('picture.edit');
    await settle();
    expect(opened, 3);
    expect(utf8.decode(draw.history.drawing.writeBytes()), contains('#0000ff'));
    draw.commands.executeById('draw.resize', <String, Object?>{'width': 240, 'height': 320});
    await save('file.save_and_close');
    final WoObject narrow = d.objectAt(d.paragraphs.first, 2)!;
    expect((narrow.width, narrow.height), (3600, 4800));

    // written and read
    final WoDocument read = WoDocument.read(d.save());
    final WoPicture last = read.pictureAt(read.paragraphs.first, 2)!;
    expect(WoSvgImage.read(read.package.bytesOf(last.svgPart!)!)!.width, 240);
    expect(WoImage.readPng(read.package.bytesOf(last.part)!).width, 960);
    history.markSaved();
    frame.close();
  });
}
