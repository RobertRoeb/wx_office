// Pencil, eraser and the colours of the paint program, and the colour dialog on
// large and small screens. Needs the Flutter port. PICTURES=DIR saves how the
// windows look.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer, RenderView;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show CustomPaint, Element, RenderBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_paint/wo_paint.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

bool _touch = false;
late final WxPaintFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxPaintFrame(width: 400, height: 300)..show();
    return true;
  }

  @override
  bool isTouch() => _touch;
}

const WoColour _black = WoColour.black;
const WoColour _clear = WoColour(0, 0, 0, alpha: 0);

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  test('hue, saturation and value', () {
    for (final (int, int, int) c in <(int, int, int)>[(0, 0, 0), (255, 255, 255), (200, 30, 31), (1, 254, 128), (90, 20, 250)]) {
      final WoHsv hsv = woRgbToHsv(c.$1, c.$2, c.$3);
      expect(woHsvToRgb(hsv), (red: c.$1, green: c.$2, blue: c.$3));
    }
    const WoHsv blue = (hue: 240, saturation: 0.5, value: 1);
    expect(woRgbToHsv(255, 0, 0).hue, 0);
    expect(woRgbToHsv(0, 0, 255).hue, 240);
    expect(woRgbToHsv(9, 9, 9, like: blue).hue, 240, reason: 'a grey keeps the hue');
    expect(woRgbToHsv(0, 0, 0, like: blue), (hue: 240.0, saturation: 0.5, value: 0.0));
  });

  testWidgets('drawing by hand, and choosing colours', (WidgetTester tester) async {
    final Directory folder = Directory.systemTemp.createTempSync('wo_paint_draw_');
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

    Future<void> picture(String name) async {
      final String? to = Platform.environment['PICTURES'];
      if (to == null) return;
      final RenderView view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final OffsetLayer layer = view.layer! as OffsetLayer;
      final ui.Image image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final ByteData data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$to/$name.png').writeAsBytesSync(data.buffer.asUint8List());
    }

    // where the window of the class [name] is
    Rect placeOf(String name) {
      final Element element = find
          .byType(CustomPaint)
          .evaluate()
          .firstWhere((Element e) => switch ((e.widget as CustomPaint).painter) {
                final WxCustomPainter p => '${p.window.runtimeType}' == name,
                _ => false,
              });
      final RenderBox box = element.renderObject! as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }

    await size(1500, 900);
    _App().run();
    await settle();
    final WxPaintFrame frame = _frame;
    WoColour at(int x, int y) => frame.history.image.pixel(x, y);
    void run(String id, [Map<String, Object?> params = const <String, Object?>{}]) => frame.commands.executeById(id, params);
    final Offset origin = placeOf('WxPaintView').topLeft + const Offset(16, 16);
    Offset on(int x, int y) => origin + Offset(x + 0.5, y + 0.5);

    // the line is in the image while it is drawn, and one step
    expect(frame.state.tool, WoPaintTool.pencil);
    final TestGesture g = await tester.startGesture(on(20, 20), kind: ui.PointerDeviceKind.mouse);
    expect(at(20, 20), _black);
    await g.moveTo(on(60, 20));
    await g.moveTo(on(60, 60));
    expect((at(40, 20), at(60, 40), frame.history.canUndo, frame.history.isPreview), (_black, _black, false, true));
    await g.up();
    await settle();
    expect((at(40, 20), at(60, 60), frame.history.savePoint, frame.history.isPreview), (_black, _black, 1, false));
    run('edit.undo');
    expect((at(40, 20), at(60, 60)), (WoColour.white, WoColour.white));
    run('edit.redo');

    // two quick clicks are two dots
    for (int i = 0; i < 2; i++) {
      await tester.tapAt(on(100 + i * 3, 100), kind: ui.PointerDeviceKind.mouse);
    }
    expect((at(100, 100), at(103, 100), frame.history.savePoint), (_black, _black, 3));

    // the eraser has a width of its own, and paints the background colour
    run('paint.eraser');
    expect((frame.state.width, frame.state.lineWidth), (16, 2));
    Future<void> erase(int x0, int y0, int x1, int y1) async {
      final TestGesture g = await tester.startGesture(on(x0, y0), kind: ui.PointerDeviceKind.mouse);
      await g.moveTo(on(x1, y1));
      await g.up();
      await settle(2);
    }

    await erase(30, 20, 40, 20);
    expect((at(20, 20), at(35, 20), at(55, 20)), (_black, WoColour.white, _black));
    run('paint.background', <String, Object?>{'colour': '#00FF00'});
    await erase(50, 20, 50, 20);
    expect(at(50, 20), const WoColour(0, 255, 0));
    run('paint.swap_colours');
    expect((frame.state.colour, frame.state.background), ('#00ff00', '#000000'));
    run('paint.background', <String, Object?>{'colour': 'transparent'});
    expect(frame.commands.find('paint.swap_colours')!.isEnabled, isFalse);
    await erase(20, 150, 300, 150);
    await erase(60, 45, 60, 60);
    expect((at(150, 150), at(60, 50)), (_clear, _clear));
    expect(frame.state.toolColour, _clear);
    await picture('paint');
    run('edit.undo');
    expect(at(60, 50), _black);

    // an image with transparent places is erased to transparent from the start
    expect(frame.state.background, 'transparent');

    // the dialog: the marker, a colour of the table, cancel and OK
    frame.commands.executeById('paint.choose_colour');
    await settle();
    await picture('dialog_large');
    final Rect field = placeOf('_WxColourPad');
    expect(field.size, const Size(256, 200));
    await tester.tapAt(field.topRight + const Offset(-1, 1));
    await settle(2);
    await tester.tapAt(placeOf('_WxColourTable').topRight + const Offset(-8, 8));
    await settle(2);
    await tester.tap(find.text('Cancel'));
    await settle();
    expect(frame.state.colour, '#00ff00');
    frame.commands.executeById('paint.choose_colour');
    await settle();
    // (from black to white in the first row)
    await tester.tapAt(placeOf('_WxColourTable').topRight + const Offset(-8, 8));
    await settle(2);
    await tester.tap(find.text('Ok'));
    await settle();
    expect(frame.state.colour, '#ffffff');

    // the popup of a group folded up: it stays open after a choice with a
    // mouse, and closes on a touch device
    Map<WxWindow, Rect> painted() => <WxWindow, Rect>{
          for (final Element e in find.byType(CustomPaint).evaluate())
            if ((e.widget as CustomPaint).painter case final WxCustomPainter p)
              if (e.renderObject case final RenderBox box) p.window: box.localToGlobal(Offset.zero) & box.size,
        };

    for (final bool touch in <bool>[false, true]) {
      _touch = touch;
      await size(touch ? 375 : 500, 760);
      tester.takeException(); // (the ribbon at its first layout in the new size)
      final MapEntry<WxWindow, Rect> group = painted().entries.firstWhere((MapEntry<WxWindow, Rect> e) =>
          e.key is WxRibbonPanel && (e.key as WxRibbonPanel).isMinimised() && e.key.getLabel() == 'Selection');
      final WxRibbonPanel panel = group.key as WxRibbonPanel;
      run('paint.pencil');
      await tester.tapAt(group.value.center);
      await settle();
      final WxRibbonPanel popup = panel.getExpandedPanel()!;
      final Rect buttons = painted()
          .entries
          .firstWhere((MapEntry<WxWindow, Rect> e) => e.key is WxRibbonButtonBar && identical(e.key.getParent(), popup))
          .value;
      await tester.tapAt(buttons.centerLeft + const Offset(20, 0));
      await settle();
      expect(frame.state.tool, WoPaintTool.select);
      expect(panel.getExpandedPanel(), touch ? isNull : isNotNull, reason: 'touch: $touch');
      if (!touch) panel.hideExpanded();
      await settle();
    }

    // a phone, upright and held sideways
    _touch = true;
    for (final (String name, double width, double height) in <(String, double, double)>[
      ('dialog_phone', 375, 760),
      ('dialog_phone_low', 760, 375),
    ]) {
      await size(width, height);
      tester.takeException(); // (the ribbon at its first layout in the new size)
      frame.commands.executeById('paint.choose_background');
      await settle(6);
      expect(tester.takeException(), isNull, reason: name);
      await picture(name);
      final Rect screen = Offset.zero & Size(width, height);
      for (final String part in <String>['_WxColourPad', '_WxColourPreview']) {
        final Rect place = placeOf(part);
        expect(screen.contains(place.topLeft) && screen.contains(place.bottomRight), isTrue, reason: '$name $part $place');
      }
      // a finger moves the marker
      final Rect field = placeOf('_WxColourPad');
      final TestGesture finger = await tester.startGesture(field.center);
      await finger.moveTo(field.bottomLeft + const Offset(1, -1));
      await finger.up();
      await settle(2);
      final WxNotebook pages =
          painted().keys.map((WxWindow w) => w.getParent()?.getParent()).whereType<WxNotebook>().first;
      expect(pages.getSelection(), 0, reason: 'the finger moved the marker, not the pages');
      for (final (int page, String title) in <String>['Palette', 'RGB', 'HSV'].indexed) {
        await tester.tap(find.text(title));
        await settle(4);
        expect(tester.takeException(), isNull, reason: '$name $title');
        await picture('${name}_$title');
        final Rect place = placeOf(page == 0 ? '_WxColourTable' : '_WxColourPad');
        expect(screen.contains(place.topLeft) && screen.contains(place.bottomRight), isTrue, reason: '$name $title $place');
        if (page == 1) {
          // red, to its end
          final TestGesture finger = await tester.startGesture(place.center);
          await finger.moveTo(place.centerRight - const Offset(1, 0));
          await finger.up();
          await settle(2);
          expect(pages.getSelection(), 2);
        }
      }
      // the phone is turned while the dialog is open
      for (final (String way, double w, double h) in <(String, double, double)>[
        ('turned', height, width),
        ('back', width, height),
      ]) {
        await size(w, h);
        tester.takeException(); // (the first layout in the new size is still the one of before)
        final Rect now = Offset.zero & Size(w, h);
        expect(placeOf('_WxColourPreview').bottom <= tester.getRect(find.text('RGB')).top, h > w, reason: '$name $way');
        for (final String title in <String>['Palette', 'RGB', 'HSV']) {
          await tester.tap(find.text(title));
          await settle(4);
          expect(tester.takeException(), isNull, reason: '$name $way $title');
          for (final MapEntry<WxWindow, Rect> e in painted().entries) {
            if (e.key.getParent()?.getParent() is! WxNotebook) continue;
            expect(now.contains(e.value.topLeft) && now.contains(e.value.bottomRight), isTrue,
                reason: '$name $way $title ${e.value}');
          }
        }
        await picture('${name}_$way');
      }
      final Finder ok = find.textContaining(RegExp(r'^(ok|OK|Ok)$'));
      await tester.tap(ok.last);
      await settle(6);
      expect(frame.state.background, startsWith('#ff'), reason: name);
      run('paint.background', <String, Object?>{'colour': 'transparent'});
    }
    frame.close(true);
  });
}
