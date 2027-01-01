// Selecting, moving, the clipboard and cropping in the paint program. Needs
// the Flutter port.

import 'dart:io';
import 'dart:ui' show PointerDeviceKind, Size;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_paint/src/image_files.dart';
import 'package:wo_paint/wo_paint.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    WxStartFrame.showStart();
    return true;
  }
}

WxPaintView _viewOf(WxWindow window) {
  for (int i = 0; i < window.getChildCount(); i++) {
    final WxWindow? child = window.getChild(i);
    if (child is WxPaintView) return child;
  }
  throw StateError('no view');
}

const WoColour _red = WoColour(255, 0, 0);

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('selection, clipboard, crop', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_paint_selection_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    String? system;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') system = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      if (call.method == 'Clipboard.getData') return <String, Object?>{'text': system};
      return null;
    });
    Future<void> settle() async {
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    _App().run();
    await settle();
    final WoImage image = WoImage(100, 80)..fill(const WoImageRect(10, 10, 20, 10), _red);
    final WxPaintFrame frame = WxPaintFrame.withSession(WoImageSession.created(image))..show();
    await settle();
    final WxPaintView view = _viewOf(frame);
    WoColour at(int x, int y) => frame.history.image.pixel(x, y);
    bool enabled(String id) => frame.commands.find(id)!.isEnabled;
    void run(String id) => frame.commands.executeById(id);
    expect(frame.history.isModified, isTrue, reason: 'not saved anywhere');
    expect((enabled('edit.cut'), enabled('paint.crop'), enabled('edit.delete')), (false, false, false));

    // with the mouse: select, move, and move on
    run('paint.select');
    Offset? origin;
    // (where the view is: its first pixel is found by selecting)
    for (double y = 60; y < 400 && origin == null; y += 4) {
      final TestGesture probe = await tester.startGesture(Offset(4, y), kind: PointerDeviceKind.mouse);
      await probe.moveTo(Offset(60, y + 60));
      await probe.up();
      await tester.pump();
      final WoImageRect? s = view.selection;
      if (s != null && s.top == 0 && s.bottom < 60) origin = Offset(60.0 - (s.right - 1), y + 60 - (s.bottom - 1));
    }
    expect(origin, isNotNull);
    Future<void> drag(int x0, int y0, int x1, int y1) async {
      final TestGesture g =
          await tester.startGesture(origin! + Offset(x0.toDouble(), y0.toDouble()), kind: PointerDeviceKind.mouse);
      await g.moveTo(origin! + Offset((x0 + x1) / 2, (y0 + y1) / 2));
      await g.moveTo(origin! + Offset(x1.toDouble(), y1.toDouble()));
      await g.up();
      await settle();
    }

    await drag(90, 70, 92, 72); // away from what is selected
    await drag(5, 5, 34, 24);
    expect(view.selection, const WoImageRect(5, 5, 30, 20));
    expect(enabled('paint.crop'), isTrue);
    final int steps = frame.history.savePoint;
    await drag(10, 10, 50, 40);
    expect(view.selection, const WoImageRect(45, 35, 30, 20));
    expect((at(10, 10), at(50, 40)), (WoColour.white, _red));
    await drag(50, 40, 51, 40);
    expect((at(50, 40), at(51, 40)), (WoColour.white, _red));
    expect(frame.history.savePoint, steps + 1, reason: 'one step');
    run('edit.undo');
    expect((at(10, 10), view.selection), (_red, null));

    // while the button is down nothing is in the image, then one step
    view.select(const WoImageRect(10, 10, 20, 10));
    final int before = frame.history.savePoint;
    Offset on(int x, int y) => origin! + Offset(x.toDouble(), y.toDouble());
    TestGesture held = await tester.startGesture(on(15, 15), kind: PointerDeviceKind.mouse);
    await held.moveTo(on(35, 25));
    await held.moveTo(on(55, 45));
    expect(view.selection, const WoImageRect(50, 40, 20, 10));
    expect((frame.history.savePoint, at(10, 10), at(50, 40)), (before, _red, WoColour.white));
    expect(view.selectedImage!.pixel(0, 0), _red);
    // something else is done meanwhile: first the piece is put there
    run('edit.deselect');
    expect((frame.history.savePoint, at(10, 10), at(50, 40)), (before + 1, WoColour.white, _red));
    await held.moveTo(on(5, 5));
    await held.up();
    expect((frame.history.savePoint, view.selection, at(50, 40)), (before + 1, null, _red));
    // undo while dragging: the drag is over
    view.select(const WoImageRect(50, 40, 20, 10));
    held = await tester.startGesture(on(55, 45), kind: PointerDeviceKind.mouse);
    await held.moveTo(on(75, 65));
    run('edit.undo');
    await held.moveTo(on(5, 5));
    await held.up();
    expect((frame.history.savePoint, view.selection, at(10, 10)), (before, null, _red));

    // cut and paste
    view.select(const WoImageRect(10, 10, 20, 10));
    run('edit.cut');
    await settle();
    expect(at(10, 10), WoColour.white);
    run('edit.paste');
    await settle();
    expect(view.selection, const WoImageRect(0, 0, 20, 10));
    expect((at(0, 0), at(19, 9), at(20, 9)), (_red, _red, WoColour.white));
    view.moveSelection(70, 60);
    expect((at(0, 0), at(70, 60)), (WoColour.white, _red));
    // deleted again: as if it had not been pasted
    run('edit.delete');
    expect((at(70, 60), view.selection), (WoColour.white, null));
    expect(find.textContaining('no picture'), findsNothing);

    // a picture larger than the image, then crop
    final WoImage large = WoImage(150, 90, background: _red);
    view.place(large);
    expect((frame.history.image.width, frame.history.image.height), (150, 90));
    view.select(const WoImageRect(140, 0, 400, 5));
    run('paint.crop');
    await settle();
    expect((frame.history.image.width, frame.history.image.height), (10, 5));
    run('edit.undo');
    run('edit.undo');
    await settle();
    expect((frame.history.image.width, frame.history.image.height), (100, 80));

    // the clipboard still has the piece: a new image with it
    final WxClipboard clipboard = wxGetClipboard();
    expect(clipboard.open(), isTrue);
    final WoImage? copied = await woClipboardImage(clipboard);
    clipboard.close();
    expect((copied!.width, copied.height, copied.pixel(3, 3)), (20, 10, _red));
    run('edit.select_all');
    expect(view.selection, frame.history.image.bounds);
    run('edit.deselect');
    expect(view.selection, isNull);
    frame.history.markSaved();
    run('file.new_from_clipboard');
    await settle();
    expect((frame.history.image.width, frame.history.image.height), (20, 10));
    expect(frame.history.isModified, isTrue);
    // nothing selected: the whole image is copied, and cutting does nothing
    view.place(large);
    run('edit.deselect');
    run('edit.copy');
    await settle();
    expect(clipboard.open(), isTrue);
    final WoImage? whole = await woClipboardImage(clipboard);
    clipboard.close();
    expect((whole!.width, whole.height, whole.pixel(149, 89)), (150, 90, _red));
    expect(frame.commands.find('edit.cut')!.isEnabled, isFalse);
    // (its timers end with it)
    frame.close(true);
  });
}
