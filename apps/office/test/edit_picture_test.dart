// A picture of a document is edited in the paint program and put back. Needs
// the Flutter port.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_paint/wo_paint.dart';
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

class _Image implements WoEmbeddedImage {
  _Image(this.bytes, this.shown);

  @override
  final Uint8List bytes;
  @override
  final ({int quarterTurns, bool flipHorizontal, bool flipVertical}) shown;
  Uint8List? replaced;
  int closed = 0;

  @override
  String get name => 'Picture';
  @override
  void replace(Uint8List file, {Future<Uint8List> Function()? picture}) => replaced = file;
  @override
  void editorClosed() => closed++;
}

const WoColour _red = WoColour(255, 0, 0);

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('edited in the paint program', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_edit_picture_');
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
    WxPaintFrame? paint;
    int opened = 0;
    woEditImage = (WoEmbeddedImage image) async {
      opened++;
      final WoImageEditor editor = await WxPaintFrame.openEmbedded(image);
      paint = editor as WxPaintFrame;
      return editor;
    };

    final WxMainFrame frame = WxMainFrame()..show();
    await settle();
    final WoDocument d = frame.document.document;
    final WoHistory history = frame.document.history;
    final Uint8List original = WoImage(40, 30).writePng();
    expect(frame.commands.find('picture.edit')!.isEnabled, isFalse);
    history.apply(WoInsertText(d.paragraphs.first, 0, 'ab'));
    history.apply(WoInsertFragment(d.paragraphs.first, 1, WoFragment.picture(WoImageData.read(original)!)));
    WoImage shown() => WoImage.readPng(d.package.bytesOf(d.pictureAt(
        d.paragraphs.first, d.paragraphs.first.text.indexOf(woObjectCharacter))!.part)!);
    void select(int offset) => frame.select((
          anchor: (paragraph: d.paragraphs.first, offset: offset),
          caret: (paragraph: d.paragraphs.first, offset: offset + 1)
        ));

    select(0);
    await settle();
    expect(frame.commands.find('picture.edit')!.isEnabled, isFalse, reason: 'a letter');
    select(1);
    await settle();
    expect(frame.commands.find('picture.edit')!.isEnabled, isTrue);
    frame.commands.executeById('picture.edit');
    await settle();
    expect((paint!.history.image.width, paint!.history.image.height), (40, 30));
    expect(paint!.commands.find('file.new')!.isEnabled, isFalse);

    // the same picture again: the same window
    frame.commands.executeById('picture.edit');
    await settle();
    expect(opened, 1);

    // text typed meanwhile; saved twice, each one step
    history.apply(WoInsertText(d.paragraphs.first, 0, 'xyz'));
    paint!.history.apply(const WoDrawLine(0, 5, 39, 5, colour: _red));
    paint!.commands.executeById('file.save');
    await settle();
    expect(paint!.history.isModified, isFalse);
    expect(shown().pixel(3, 5), _red);
    history.undo();
    expect(shown().pixel(3, 5), WoColour.white);
    expect(d.paragraphs.first.text, 'xyza${woObjectCharacter}b');
    paint!.history.apply(const WoDrawLine(0, 9, 39, 9, colour: _red));
    paint!.commands.executeById('file.save_and_close');
    await settle();
    expect((shown().pixel(3, 5), shown().pixel(3, 9)), (_red, _red));
    expect(paint!.isBeingDeleted(), isTrue);

    // moved in the document while the paint program is open, with a second
    // picture that shows the same image
    WoTextPoint at(int offset) => (paragraph: d.paragraphs.first, offset: offset);
    WoViewSelection part(int offset) => (
          map: WoTextMap(woLayoutDocument(d).pages),
          anchor: WoTextPosition(d.paragraphs.first, offset),
          caret: WoTextPosition(d.paragraphs.first, offset + 1)
        );
    Uint8List bytes(int offset) => d.package.bytesOf(d.pictureAt(d.paragraphs.first, offset)!.part)!;
    history.apply(WoInsertFragment(d.paragraphs.first, 6, d.copyFragment(at(4), at(5))));
    select(4);
    await settle();
    frame.commands.executeById('picture.edit');
    await settle();
    expect(opened, 2);
    woDropText(history, part(4), WoTextPosition(d.paragraphs.first, 1), copy: false);
    expect(d.paragraphs.first.text, 'x${woObjectCharacter}yzab$woObjectCharacter');
    await settle();
    // it is the same picture: no second window
    select(1);
    await settle();
    frame.commands.executeById('picture.edit');
    await settle();
    expect(opened, 2);
    final Uint8List other = bytes(6);
    paint!.history.apply(const WoDrawLine(0, 20, 39, 20, colour: _red));
    paint!.commands.executeById('file.save');
    await settle();
    expect(WoImage.readPng(bytes(1)).pixel(3, 20), _red);
    expect(bytes(6), other);
    // deleted, which Undo takes back: Save finds it again
    history.apply(WoDeleteText(at(1), at(2)));
    history.undo();
    paint!.history.apply(const WoDrawLine(0, 22, 39, 22, colour: _red));
    paint!.commands.executeById('file.save_and_close');
    await settle();
    expect(WoImage.readPng(bytes(1)).pixel(3, 22), _red);
    expect(bytes(6), other);
    history.apply(WoDeleteText(at(6), at(7)));
    woDropText(history, part(1), WoTextPosition(d.paragraphs.first, 5), copy: false);
    expect(d.paragraphs.first.text, 'xyza${woObjectCharacter}b');
    await settle();

    // the picture was deleted: the image stays in the paint program
    select(4);
    frame.commands.executeById('picture.edit');
    await settle();
    expect(opened, 3);
    paint!.history.apply(const WoDrawLine(0, 1, 39, 1, colour: _red));
    history.apply(WoDeleteText((paragraph: d.paragraphs.first, offset: 4), (paragraph: d.paragraphs.first, offset: 5)));
    paint!.commands.executeById('file.save_and_close');
    await settle();
    expect(paint!.isBeingDeleted(), isFalse);
    expect(paint!.history.isModified, isTrue);
    expect(find.textContaining('not in the document any more'), findsOneWidget);

    // (the app runs in one test only)
    await _turned(settle);
    await _jpeg(settle);
  });
}

// A turned and mirrored picture is edited as it is shown.
Future<void> _turned(Future<void> Function() settle) async {
  final WoImage image = WoImage(4, 2)..fill(const WoImageRect(0, 0, 1, 1), _red);
  final _Image embedded = _Image(image.writePng(), (quarterTurns: 1, flipHorizontal: true, flipVertical: false));
  final WxPaintFrame paint = await WxPaintFrame.openEmbedded(embedded) as WxPaintFrame;
  await settle();
  final WoImage edited = paint.history.image;
  // mirrored it is at the right, turned at the bottom right
  expect((edited.width, edited.height, edited.pixel(1, 3)), (2, 4, _red));
  paint.history.apply(const WoDrawLine(0, 0, 0, 0, colour: WoColour(0, 0, 255)));
  paint.commands.executeById('file.save_and_close');
  await settle();
  final WoImage saved = WoImage.readPng(embedded.replaced!);
  expect((saved.width, saved.height, saved.pixel(0, 0), saved.pixel(3, 1)), (4, 2, _red, const WoColour(0, 0, 255)));
  expect(embedded.closed, 1);
}

// A JPEG image stays one.
Future<void> _jpeg(Future<void> Function() settle) async {
  final _Image embedded =
      _Image(WoImage(16, 16).writeJpeg(), (quarterTurns: 0, flipHorizontal: false, flipVertical: false));
  final WxPaintFrame paint = await WxPaintFrame.openEmbedded(embedded) as WxPaintFrame;
  await settle();
  paint.history.apply(const WoDrawLine(0, 8, 15, 8, colour: _red, width: 5));
  paint.commands.executeById('file.save');
  await settle();
  expect(WoImageData.read(embedded.replaced!)!.format, WoImageFormat.jpeg);
  paint.commands.executeById('file.close');
  await settle();
  expect(embedded.closed, 1);
}
