// Selecting an area of one colour with the magic wand in the paint program, and
// its tolerance. Needs the Flutter port.

import 'dart:io';
import 'dart:ui' show PointerDeviceKind, Size;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_image/wo_image.dart';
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
// the left side, and a square in it
const WoColour _grey = WoColour(100, 100, 100);
const WoColour _light = WoColour(120, 110, 100);
const WoColour _cyan = WoColour(0, 255, 255);

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('magic wand', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_paint_wand_');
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
    final WoImage image = WoImage(100, 80, background: _red)
      ..fill(const WoImageRect(0, 0, 60, 80), _grey)
      ..fill(const WoImageRect(20, 20, 10, 10), _light);
    final WxPaintFrame frame = WxPaintFrame.withSession(WoImageSession.created(image))..show();
    await settle();
    final WxPaintView view = _viewOf(frame);
    WoColour at(int x, int y) => frame.history.image.pixel(x, y);
    void run(String id) => frame.commands.executeById(id);

    // where the view is: its first pixel is found by selecting
    run('paint.select');
    Offset? origin;
    for (double y = 60; y < 400 && origin == null; y += 4) {
      final TestGesture probe = await tester.startGesture(Offset(4, y), kind: PointerDeviceKind.mouse);
      await probe.moveTo(Offset(60, y + 60));
      await probe.up();
      await tester.pump();
      final WoImageRect? s = view.selection;
      if (s != null && s.top == 0 && s.bottom < 60) origin = Offset(60.0 - (s.right - 1), y + 60 - (s.bottom - 1));
    }
    expect(origin, isNotNull);
    Future<void> drag(List<(int, int)> way) async {
      Offset on((int, int) p) => origin! + Offset(p.$1.toDouble(), p.$2.toDouble());
      final TestGesture g = await tester.startGesture(on(way.first), kind: PointerDeviceKind.mouse);
      for (final (int, int) p in way.skip(1)) {
        await g.moveTo(on(p));
      }
      await g.up();
      await settle();
    }

    run('edit.deselect');
    Future<void> click(int x, int y) => drag(<(int, int)>[(x, y)]);
    run('paint.wand');
    expect(frame.commands.find('paint.wand')!.isChecked, isTrue);
    void tolerance(int value) =>
        frame.commands.executeById('paint.tolerance', <String, Object?>{'difference': value});

    // exactly the same colour, then nearly: the last click counts again
    tolerance(0);
    await click(5, 5);
    expect((view.selection, view.selectionMask!.contains(25, 25)), (const WoImageRect(0, 0, 60, 80), false));
    tolerance(20);
    expect((view.selection, view.selectionMask!.contains(25, 25)), (const WoImageRect(0, 0, 60, 80), true));
    tolerance(255);
    expect(view.selection, frame.history.image.bounds);
    tolerance(999);
    expect(frame.state.tolerance, 255);
    tolerance(0);
    expect(view.selectionMask!.contains(25, 25), isFalse);
    expect(frame.history.canUndo, isFalse, reason: 'selecting is no step');

    // a click in the selected part selects anew, also beside its shape
    tolerance(20);
    await click(25, 25);
    expect(view.selection, const WoImageRect(0, 0, 60, 80));
    tolerance(0);
    expect(view.selection, const WoImageRect(20, 20, 10, 10), reason: 'from the last click');
    await click(80, 40);
    expect(view.selection, const WoImageRect(60, 0, 40, 80));
    await click(-5, 5);
    expect(view.selection, isNull);

    // a drag moves the part, one step; then the tolerance selects nothing new
    await click(25, 25);
    await drag(<(int, int)>[(25, 25), (40, 40), (75, 55)]);
    expect(view.selection, const WoImageRect(70, 50, 10, 10));
    expect((at(25, 25), at(75, 55)), (WoColour.white, _light));
    tolerance(255);
    expect(view.selection, const WoImageRect(70, 50, 10, 10));
    tolerance(0);
    // a click on the piece: a part of the image from now on
    await click(75, 55);
    expect((view.selection, frame.history.savePoint), (const WoImageRect(70, 50, 10, 10), 1));
    run('edit.undo');
    expect((at(25, 25), at(75, 55)), (_light, _red));

    // filters and Delete change only the area; it stays selected after a filter
    await click(80, 40);
    run('filter.invert');
    expect((at(80, 40), at(5, 5), view.selection), (_cyan, _grey, const WoImageRect(60, 0, 40, 80)));
    tolerance(255);
    expect(view.selection, const WoImageRect(60, 0, 40, 80), reason: 'the image has changed since the click');
    run('edit.undo');
    tolerance(0);
    await click(5, 5);
    run('edit.delete');
    expect((at(5, 5), at(25, 25), at(80, 40)), (WoColour.white, _light, _red));
    run('edit.undo');
    expect(at(5, 5), _grey);
    frame.history.markSaved();
    // (its timers end with it)
    frame.history.markSaved();
    frame.close(true);
  });
}
