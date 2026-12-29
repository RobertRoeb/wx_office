// The filters of the paint program: the preview in the window, which does not
// change the image, and applying them. Needs the Flutter port. PICTURES=DIR
// saves how the windows look.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer, RenderView;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show CustomPaint, Element, RenderBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_paint/wo_paint.dart';
import 'package:wx_dart/wx_dart.dart';

late final WxPaintFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxPaintFrame(width: 1000, height: 1200)..show();
    return true;
  }
}

const WoColour _red = WoColour(200, 40, 40);
const WoColour _cyan = WoColour(55, 215, 215);
const WoColour _grey = WoColour(88, 88, 88);

// (whichever library of Flutter it comes from)
final Finder _sliders = find.byWidgetPredicate((Widget w) => '${w.runtimeType}' == 'Slider');

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('filters with a preview', (WidgetTester tester) async {
    final Directory folder = Directory.systemTemp.createTempSync('wo_paint_filter_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle([int times = 4]) async {
      for (int i = 0; i < times; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> size(double width, double height) async {
      await tester.binding.setSurfaceSize(Size(width, height));
      await settle();
    }

    Future<WoImage> screen([String name = '']) async {
      final RenderView view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final OffsetLayer layer = view.layer! as OffsetLayer;
      final ui.Image image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final ByteData data = (await image.toByteData())!;
      final WoImage result = WoImage.fromRgba(image.width, image.height, data.buffer.asUint8List());
      final String? to = Platform.environment['PICTURES'];
      if (to != null && name.isNotEmpty) File('$to/$name.png').writeAsBytesSync(result.writePng());
      return result;
    }

    (WxPaintView, Rect) viewAndPlace() {
      for (final Element e in find.byType(CustomPaint).evaluate()) {
        if ((e.widget as CustomPaint).painter case final WxCustomPainter p) {
          if ((p.window, e.renderObject) case (final WxPaintView view, final RenderBox box)) {
            return (view, box.localToGlobal(Offset.zero) & box.size);
          }
        }
      }
      throw StateError('no view');
    }

    Rect viewPlace() => viewAndPlace().$2;

    await size(1300, 800);
    _App().run();
    await settle();
    final WxPaintFrame frame = _frame;
    final WoImageHistory history = frame.history;
    WoColour at(int x, int y) => history.image.pixel(x, y);
    void run(String id, [Map<String, Object?> params = const <String, Object?>{}]) => frame.commands.executeById(id, params);
    final Offset origin = viewPlace().topLeft + const Offset(16, 16);
    // where a pixel of the image is on [screen]: the window of 1300 × 800 is in
    // the middle of it
    ({int x, int y}) place(WoImage screen, int x, int y) {
      final double scale = screen.width / 1300;
      final double top = (screen.height - 800 * scale) / 2;
      return (x: ((origin.dx + x + 0.5) * scale).floor(), y: (top + (origin.dy + y + 0.5) * scale).floor());
    }

    // the colour that is seen at a pixel of the image
    Future<WoColour> seen(int x, int y, [String name = '']) async {
      final WoImage shown = await screen(name);
      final ({int x, int y}) p = place(shown, x, y);
      return shown.pixel(p.x, p.y);
    }

    Future<void> select(int x0, int y0, int x1, int y1) async {
      run('paint.select');
      final TestGesture g = await tester.startGesture(origin + Offset(x0 + 0.5, y0 + 0.5), kind: ui.PointerDeviceKind.mouse);
      await g.moveTo(origin + Offset(x1 + 0.5, y1 + 0.5));
      await g.up();
      await settle(2);
    }

    // drags the slider number [index] to its end
    Future<void> slide(int index, {required bool toEnd}) async {
      final Rect r = tester.getRect(_sliders.at(index));
      final TestGesture g = await tester.startGesture(r.center, kind: ui.PointerDeviceKind.mouse);
      await g.moveTo(toEnd ? r.centerRight : r.centerLeft);
      await g.up();
      await settle(4);
    }

    history.apply(const WoDrawRectangle(0, 0, 299, 199, fill: _red));
    // without settings: the whole image, or the selected part, which stays selected
    run('filter.invert');
    expect((at(10, 10), at(400, 400), history.savePoint), (_cyan, WoColour.black, 2));
    run('edit.undo');
    await select(50, 50, 99, 99);
    expect(frame.hasSelection, isTrue);
    run('filter.invert');
    expect((at(49, 49), at(50, 50), at(99, 99), at(100, 100)), (_red, _cyan, _cyan, _red));
    expect(frame.hasSelection, isTrue);
    run('edit.undo');
    expect(at(60, 60), _red);

    // for programs, with numbers
    run('filter.adjust', <String, Object?>{'saturation': -100});
    expect(at(60, 60), _grey);
    run('edit.undo');
    expect(() => frame.commands.find('filter.blur')!.codec.check(WoParamReader('filter.blur', const <String, Object?>{'radius': 0})), throwsA(anything));

    // the preview is seen, in the selected part, and the image is as it was
    run('filter.choose_adjust');
    await settle();
    expect(_sliders, findsNWidgets(3));
    await slide(2, toEnd: false);
    expect(await seen(60, 60, 'filter_adjust'), _grey);
    expect(await seen(120, 120), _red);
    expect((at(60, 60), history.savePoint, history.isPreview), (_red, 1, false));
    // nothing is drawn meanwhile
    await tester.tapAt(origin + const Offset(200, 150), kind: ui.PointerDeviceKind.mouse);
    expect(frame.hasSelection, isTrue);
    // it follows the selection
    run('edit.deselect');
    await settle();
    expect(await seen(120, 120), _grey);
    // Cancel
    await tester.tap(find.text('Cancel'));
    await settle();
    expect(_sliders, findsNothing);
    expect(await seen(120, 120), _red);
    expect(history.savePoint, 1);

    // OK applies it to all of the image, not only to what is seen
    run('filter.choose_adjust');
    await settle();
    await slide(0, toEnd: false);
    await tester.tap(find.text('OK'));
    await settle();
    expect((at(10, 10), at(999, 1199), history.savePoint), (WoColour.black, WoColour.black, 2));
    expect(await seen(120, 120), WoColour.black);
    run('edit.undo');
    await settle();
    expect(await seen(120, 120), _red);

    // the preview of the blur is equal to the result, also after scrolling
    final WxPaintView view = viewAndPlace().$1;
    run('filter.choose_blur');
    await settle();
    await slide(0, toEnd: true);
    final WoImage near = await screen('filter_blur');
    view.scroll(0, 10);
    await settle(6);
    final WoImage scrolled = await screen();
    view.scroll(0, 0);
    await settle(6);
    // Enter is OK
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle();
    expect(_sliders, findsNothing);
    expect(history.savePoint, 2);
    expect(at(299, 100), isNot(anyOf(_red, WoColour.white)));
    expect(await seen(299, 100), at(299, 100));
    void same(WoImage before, WoImage after) {
      for (int x = 0; x < 900; x += 7) {
        for (int y = 0; y < 300; y += 9) {
          final ({int x, int y}) p = place(before, x, y);
          expect(before.pixel(p.x, p.y), after.pixel(p.x, p.y), reason: '$x, $y');
        }
      }
    }

    same(near, await screen());
    view.scroll(0, 10);
    await settle();
    same(scrolled, await screen());
    view.scroll(0, 0);
    run('edit.undo');

    // a moved part is still moved after Cancel, and can be filtered
    await select(0, 0, 49, 49);
    view.moveSelection(400, 300);
    run('filter.choose_pixelate');
    await settle();
    await slide(0, toEnd: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle();
    expect(_sliders, findsNothing);
    view.moveSelection(500, 300);
    expect((at(410, 310), at(510, 310), history.savePoint), (WoColour.white, _red, 2));
    run('filter.grayscale');
    expect((at(510, 310), frame.hasSelection, history.savePoint), (_grey, true, 3));
    await settle();
    expect(await seen(510, 310), _grey);
    run('edit.undo');
    run('edit.undo');
    expect((at(10, 10), at(510, 310)), (_red, WoColour.white));

    // a phone: the parts below each other, all of them seen
    for (final (String name, double width, double height) in <(String, double, double)>[
      ('filter_phone', 375, 760),
      ('filter_phone_low', 760, 375),
    ]) {
      await size(width, height);
      tester.takeException(); // (the ribbon at its first layout in the new size)
      run('filter.choose_adjust');
      await settle(6);
      expect(tester.takeException(), isNull, reason: name);
      await screen(name);
      final Rect all = Offset.zero & Size(width, height);
      for (final Finder f in <Finder>[
        for (int i = 0; i < 3; i++) _sliders.at(i),
        find.text('OK'),
        find.text('Cancel'),
      ]) {
        final Rect r = tester.getRect(f);
        expect(all.contains(r.topLeft) && all.contains(r.bottomRight), isTrue, reason: '$name $r');
      }
      // much of the image is seen upright; sideways the ribbon leaves little
      if (height > width) {
        expect(tester.getRect(_sliders.first).top - viewPlace().top, greaterThan(300), reason: name);
      }
      // turned while it is open: the value stays, and all is seen
      await slide(0, toEnd: false);
      await size(height, width);
      tester.takeException();
      final Rect turned = Offset.zero & Size(height, width);
      for (final Finder f in <Finder>[_sliders.at(2), find.text('-100'), find.text('OK'), find.text('Cancel')]) {
        final Rect r = tester.getRect(f);
        expect(turned.contains(r.topLeft) && turned.contains(r.bottomRight), isTrue, reason: '$name turned $r');
      }
      await screen('${name}_turned');
      // the button again closes it
      run('filter.choose_adjust');
      await settle();
      expect(_sliders, findsNothing);
    }
    // closed while a filter is set: its timers stop
    run('filter.choose_blur');
    await settle(1);
    frame.close(true);
  });
}
