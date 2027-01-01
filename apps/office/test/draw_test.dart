// The drawing program: shapes drawn, moved, resized and turned with the mouse, texts, the clipboard
// and colours. Needs the Flutter port. PICTURES=DIR saves how the window looks.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer, RenderView;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show CustomPaint, EditableText, Element, RenderBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_draw/wo_draw.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wx_dart/wx_dart.dart';

late final WxDrawFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxDrawFrame(width: 400, height: 300)..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('drawing with the mouse', (WidgetTester tester) async {
    final Directory folder = Directory.systemTemp.createTempSync('wo_draw_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    String clipboard = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map<Object?, Object?>)['text']! as String;
      }
      return call.method == 'Clipboard.getData' ? <String, Object?>{'text': clipboard} : null;
    });
    Future<void> settle([int times = 2]) async {
      for (int i = 0; i < times; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<ui.Image> look() async {
      final RenderView view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      return (view.layer! as OffsetLayer).toImage(Offset.zero & tester.view.physicalSize);
    }

    Future<void> picture(String name) async {
      final String? to = Platform.environment['PICTURES'];
      if (to == null) return;
      final ByteData data = (await (await look()).toByteData(format: ui.ImageByteFormat.png))!;
      File('$to/$name.png').writeAsBytesSync(data.buffer.asUint8List());
    }

    await tester.binding.setSurfaceSize(const Size(1500, 900));
    _App().run();
    await settle(8);
    final WxDrawFrame frame = _frame;
    final WoDrawing drawing = frame.history.drawing;
    void run(String id, [Map<String, Object?> params = const <String, Object?>{}]) =>
        frame.commands.executeById(id, params);
    final Element element = find
        .byType(CustomPaint)
        .evaluate()
        .firstWhere((Element e) => switch ((e.widget as CustomPaint).painter) {
              final WxCustomPainter p => p.window is WxDrawView,
              _ => false,
            });
    final RenderBox box = element.renderObject! as RenderBox;
    final Offset view = box.localToGlobal(Offset.zero);
    // the drawing is in the middle of the view
    final Offset origin =
        view + Offset(((box.size.width - 400) / 2).floorToDouble(), ((box.size.height - 300) / 2).floorToDouble());
    Offset on(num x, num y) => origin + Offset(x.toDouble(), y.toDouble());
    Future<void> drag(List<Offset> points) async {
      final TestGesture g = await tester.startGesture(points.first, kind: ui.PointerDeviceKind.mouse);
      for (final Offset p in points.skip(1)) {
        await g.moveTo(p);
      }
      await g.up();
      await settle();
    }

    Future<void> click(Offset at) async {
      await tester.tapAt(at, kind: ui.PointerDeviceKind.mouse);
      // (no double click)
      await settle(4);
    }

    // the colour on the screen
    Future<int> pixel(num x, num y) async {
      final ui.Image image = await look();
      final ByteData data = (await image.toByteData())!;
      // (the test shows the surface in the middle of its window, scaled; and a cross where the
      // mouse is)
      final double scale = image.width / 1500;
      final Offset p = on(x + 0.5, y + 0.5) * scale + Offset(0, (image.height - 900 * scale) / 2);
      return data.getUint32((p.dy.floor() * image.width + p.dx.floor()) * 4) >> 8;
    }

    WoDrawingRect bounds([WoDrawingElement? e]) {
      final WoDrawingRect r = drawing.boundsOf(e ?? frame.selection.single)!;
      return WoDrawingRect(r.left.roundToDouble(), r.top.roundToDouble(), r.width.roundToDouble(), r.height.roundToDouble());
    }

    // a rectangle is seen while it is drawn, one step, and selected then
    run('draw.fill', <String, Object?>{'colour': '#ff0000'});
    run('draw.rectangle');
    final TestGesture g = await tester.startGesture(on(50, 60), kind: ui.PointerDeviceKind.mouse);
    await g.moveTo(on(100, 90));
    await g.moveTo(on(150, 110));
    await settle();
    expect((frame.history.isPreview, frame.history.canUndo), (true, false));
    expect(await pixel(55, 70), 0xff0000);
    await g.up();
    await settle();
    expect((frame.history.isPreview, frame.history.savePoint, frame.state.tool), (false, 1, WoDrawTool.select));
    expect(bounds(), const WoDrawingRect(50, 60, 100, 50));
    final WoDrawingElement rectangle = frame.selection.single;
    expect((rectangle.name, rectangle.attributes['fill']), ('rect', '#ff0000'));

    // moved
    await drag(<Offset>[on(100, 80), on(110, 85), on(130, 100)]);
    expect(bounds(), const WoDrawingRect(80, 80, 100, 50));
    expect((await pixel(170, 125), await pixel(60, 70)), (0xff0000, 0xffffff));
    run('edit.undo');
    expect(bounds(), const WoDrawingRect(50, 60, 100, 50));
    run('edit.redo');
    // resized at the lower right corner, turned with the handle above it
    await drag(<Offset>[on(180, 130), on(190, 150), on(200, 160)]);
    expect(bounds(), const WoDrawingRect(80, 80, 120, 80));
    await drag(<Offset>[on(140, 80 - 26), on(180, 80), on(240, 120)]);
    expect(bounds(), const WoDrawingRect(100, 60, 80, 120));
    // a turned element is resized along its own sides: the upper left handle is at the upper right now
    await drag(<Offset>[on(140, 180), on(140, 190), on(140, 200)]);
    expect(bounds(), const WoDrawingRect(100, 60, 80, 140));
    await picture('turned');
    expect(frame.history.savePoint, 5);
    // the arrow keys
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await settle();
    expect(bounds().left, 99);
    run('edit.undo');

    // an ellipse, and both in a rectangle drawn around them
    run('draw.fill', <String, Object?>{'colour': 'none'});
    expect(rectangle.attributes['fill'], 'none');
    run('edit.undo');
    run('edit.deselect');
    run('draw.fill', <String, Object?>{'colour': '#0000ff'});
    run('draw.ellipse');
    await drag(<Offset>[on(220, 40), on(250, 60), on(300, 100)]);
    expect(await pixel(235, 60), 0x0000ff);
    await click(on(20, 20));
    expect(frame.selection, isEmpty);
    await drag(<Offset>[on(20, 20), on(200, 200), on(320, 220)]);
    expect(frame.selection, hasLength(2));
    await picture('both');
    // together to half their size at the lower right corner: from (100, 40) to (300, 200)
    await drag(<Offset>[on(300, 200), on(280, 180), on(200, 120)]);
    expect((bounds(frame.selection.first), bounds(frame.selection.last)),
        (const WoDrawingRect(100, 50, 40, 70), const WoDrawingRect(160, 40, 40, 30)));
    run('edit.undo');
    // a press on what is not selected selects it, but moves nothing; only what is selected has the cursor for it
    final WxDrawView shown = ((element.widget as CustomPaint).painter! as WxCustomPainter).window as WxDrawView;
    Future<int?> cursorAt(num x, num y) async {
      await tester.sendEventToBinding(PointerHoverEvent(position: on(x, y), kind: ui.PointerDeviceKind.mouse));
      await settle();
      return shown.getCursor()?.getStockCursor();
    }

    final WoDrawingElement ellipse = frame.selection.last;
    await click(on(20, 20));
    await click(on(140, 130));
    expect(identical(frame.selection.single, rectangle), isTrue);
    expect((await cursorAt(140, 130), await cursorAt(260, 70)), (wxCURSOR_SIZING, wxCURSOR_ARROW));
    final int steps = frame.history.savePoint;
    await drag(<Offset>[on(260, 70), on(270, 80), on(290, 100)]);
    expect((identical(frame.selection.single, ellipse), frame.history.savePoint), (true, steps));
    expect(shown.hasCapture(), isFalse);
    expect((await cursorAt(140, 130), await cursorAt(260, 70)), (wxCURSOR_ARROW, wxCURSOR_SIZING));
    run('edit.select_all');
    // turned around their middle
    run('draw.turn_right');
    expect(bounds(frame.selection.last), const WoDrawingRect(220, 140, 60, 80));
    run('edit.undo');

    // a line has handles at its ends
    run('draw.line');
    await drag(<Offset>[on(20, 250), on(60, 250), on(120, 270)]);
    await drag(<Offset>[on(120, 270), on(130, 260), on(140, 220)]);
    expect(frame.selection.single.name, 'line');
    expect(bounds(), const WoDrawingRect(20, 220, 120, 30));

    // dashes and width for what is selected
    run('draw.width', <String, Object?>{'units': 10});
    run('draw.dashes', <String, Object?>{'kind': 'dashed'});
    expect(drawing.styleOf(frame.selection.single).dashes, <double>[40, 20]);
    await picture('line');

    // a path of corners and a curve, closed at its first point
    run('draw.dashes', <String, Object?>{'kind': 'solid'});
    run('draw.width', <String, Object?>{'units': 2});
    run('draw.path');
    await click(on(220, 200));
    await drag(<Offset>[on(300, 200), on(310, 210), on(320, 220)]);
    await click(on(260, 280));
    expect((frame.history.isPreview, frame.selection.length), (true, 0));
    await picture('path');
    await click(on(220, 200));
    expect(frame.selection.single.attributes['d'], startsWith('M220 200C220 200 280 180 300 200C320 220 260 280 260 280L'));
    // (with the colour chosen last, not that of the line that was selected)
    expect(frame.selection.single.attributes['fill'], '#0000ff');
    // and one that Enter ends, Escape cancels, undo as well
    for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[LogicalKeyboardKey.enter, LogicalKeyboardKey.escape]) {
      final int before = frame.history.savePoint;
      run('draw.path');
      await click(on(20, 20));
      await click(on(60, 30));
      await tester.sendKeyEvent(key);
      await settle();
      expect(frame.history.isPreview, isFalse);
      expect(frame.history.savePoint, key == LogicalKeyboardKey.enter ? before + 1 : before);
    }

    // by hand: few points on a smooth line
    run('draw.pencil');
    await drag(<Offset>[for (int i = 0; i <= 60; i++) on(20 + i, 150 + (i * i) / 60)]);
    final WoDrawingElement stroke = drawing.root.elements.last;
    expect('C'.allMatches(stroke.attributes['d']!).length, inInclusiveRange(2, 10));

    // a text
    run('draw.text');
    await click(on(250, 150));
    await settle(4);
    await tester.enterText(find.byType(EditableText).last, 'Hello\nworld');
    await picture('text_dialog');
    await tester.tap(find.text('Ok'));
    await settle(4);
    final WoDrawingElement text = frame.selection.single;
    expect((text.kind, text.text, frame.state.tool), (WoDrawingKind.text, 'Hello\nworld', WoDrawTool.select));
    expect(bounds().top, lessThan(150));
    expect(bounds().bottom, greaterThan(170));
    final double height = bounds().height;
    run('draw.font_size', <String, Object?>{'units': 48});
    expect(bounds().height, closeTo(2 * height, 3));
    run('edit.undo');
    run('draw.bold');
    expect((drawing.styleOf(text).isBold, frame.state.bold), (true, true));
    // a text has a colour of its own
    expect((text.attributes['fill'], frame.state.fill), ('#000000', '#000000'));
    await settle(6);
    await picture('text');

    // copied and pasted: a little beside the first
    final WoDrawingRect first = bounds();
    run('edit.copy');
    expect(clipboard, allOf(contains('<svg'), contains('Hello')));
    run('edit.paste');
    await settle(4);
    expect(identical(frame.selection.single, text), isFalse);
    expect(bounds().left, first.left + 10);
    run('edit.duplicate');
    expect(bounds().left, first.left + 20);
    run('edit.delete');
    expect(frame.selection, isEmpty);

    // zoom: the middle stays, and what is clicked is the same
    run('view.zoom', <String, Object?>{'percent': 400});
    await settle();
    expect(frame.state.zoom, 400);
    await picture('zoom');
    run('view.fit_page');
    await settle();
    expect(frame.state.zoom, greaterThan(100));
    await picture('fit');

    // written and read again
    final WoDrawing again = WoDrawing.read(drawing.writeBytes())!;
    expect(again.items.length, drawing.items.length);
    if (Platform.environment['PICTURES'] case final String to) {
      File('$to/drawing.svg').writeAsBytesSync(drawing.writeBytes());
    }

    // a group is opened with a double click and closed with Escape
    run('view.zoom_100');
    run('edit.select_all');
    run('edit.delete');
    frame.history.apply(WoInsertElements(<WoDrawingElement>[
      WoDrawingElement.group(<WoDrawingElement>[
        WoDrawingElement.rectangle(20, 20, 40, 40),
        WoDrawingElement.rectangle(100, 20, 40, 40),
      ]),
    ]));
    await settle();
    await tester.tapAt(on(40, 40), kind: ui.PointerDeviceKind.mouse);
    expect(frame.selection.single.name, 'g');
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(on(40, 40), kind: ui.PointerDeviceKind.mouse);
    await settle(4);
    expect(frame.selection.single.name, 'rect');
    await drag(<Offset>[on(40, 40), on(50, 50), on(40, 140)]);
    expect(bounds(), const WoDrawingRect(20, 120, 40, 40));
    run('edit.deselect');
    run('edit.deselect');
    expect(frame.selection.single.name, 'g');

    expect(tester.takeException(), isNull);
    // all icons are there
    final Set<String> icons = RegExp("'([a-z]+\\.[a-z0-9_]+)': \\(grid")
        .allMatches(File('../../packages/wo_shell/lib/src/art/icons.g.dart').readAsStringSync())
        .map((RegExpMatch m) => m[1]!)
        .toSet();
    for (final WoCommand<Object> command in frame.commands.commands) {
      if (command.icon case final String icon) expect(icons, contains(icon), reason: command.id);
    }
    frame.history.markSaved();
    frame.close(true);
  });
}
