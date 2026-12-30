// Selecting a shape with the lasso in the paint program, and what is done with
// it. Needs the Flutter port.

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
const WoColour _cyan = WoColour(0, 255, 255);

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lasso', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_paint_lasso_');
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
    final WxPaintFrame frame =
        WxPaintFrame.withSession(WoImageSession.created(WoImage(100, 80, background: _red)))..show();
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
    run('paint.lasso');
    expect(frame.commands.find('paint.lasso')!.isChecked, isTrue);
    // a triangle, closed by itself: right angle at (10, 10)
    const List<(int, int)> triangle = <(int, int)>[(10, 10), (40, 10), (10, 40)];
    await drag(triangle);
    expect(view.selection, const WoImageRect(10, 10, 31, 31));
    final WoImageMask mask = view.selectionMask!;
    expect((mask.contains(12, 12), mask.contains(25, 25), mask.contains(38, 38)), (true, true, false));
    final WoImage part = view.selectedImage!;
    expect((part.pixel(2, 2), part.pixel(28, 28).alpha), (_red, 0));
    expect(frame.history.canUndo, isFalse, reason: 'selecting is no step');

    // moved, and moved on: one step, only the shape is gone from its place
    await drag(<(int, int)>[(15, 15), (30, 20), (45, 35)]);
    expect((view.selection, view.selectionMask!.contains(42, 32)), (const WoImageRect(40, 30, 31, 31), true));
    expect((at(12, 12), at(38, 38), at(42, 32)), (WoColour.white, _red, _red));
    final int steps = frame.history.savePoint;
    view.moveSelection(41, 30);
    expect((frame.history.savePoint, view.selectionMask!.rect), (steps, const WoImageRect(41, 30, 31, 31)));
    run('edit.undo');
    expect((at(12, 12), view.selection, view.selectionMask), (_red, null, null));

    // a drag that begins in the rectangle, but not in the shape, selects anew
    await drag(triangle);
    await drag(<(int, int)>[(38, 38), (60, 38), (60, 60), (38, 60)]);
    expect(view.selection, const WoImageRect(38, 38, 23, 23));
    expect(frame.history.canUndo, isFalse);

    // delete and filters change only the shape
    await drag(triangle);
    run('edit.delete');
    expect((at(12, 12), at(38, 38), view.selectionMask), (WoColour.white, _red, null));
    run('edit.undo');
    await drag(triangle);
    run('filter.invert');
    expect((at(12, 12), at(38, 38)), (_cyan, _red));
    expect(view.selectionMask, isNotNull, reason: 'stays selected');
    run('edit.undo');

    // what is moved beyond the edge is cut off when a filter makes it a part of
    // the image
    await drag(triangle);
    view.moveSelection(-10, 0);
    run('filter.invert');
    expect(view.selection, const WoImageRect(0, 0, 21, 21));
    // (white: where it was; not in the shape, so not inverted)
    expect((at(0, 0), at(20, 20), at(60, 60)), (_cyan, WoColour.white, _red));
    run('edit.undo');
    run('edit.undo');

    // all is a rectangle again; a click selects nothing; crop leaves the
    // rectangle around the shape
    await drag(triangle);
    run('edit.select_all');
    expect((view.selection, view.selectionMask), (frame.history.image.bounds, null));
    run('edit.deselect');
    run('paint.lasso');
    await drag(<(int, int)>[(50, 50)]);
    expect(view.selection, isNull);
    await drag(triangle);
    run('paint.crop');
    await settle();
    expect((frame.history.image.width, frame.history.image.height), (31, 31));
    expect(view.selectionMask, isNull);
    // (its timers end with it)
    frame.history.markSaved();
    frame.close(true);
  });
}
