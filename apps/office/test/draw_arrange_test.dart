// Order, groups, aligning, gradients, the PDF and the commands for programs in the
// drawing program. Needs the Flutter port. With PICTURES=/some/folder pictures and the PDF are
// saved there; with DRAWING=/some/file.svg that is exported, too.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show EditableText, Offset, Size;
import 'package:flutter/rendering.dart' show OffsetLayer, RenderView;
import 'package:flutter/services.dart' show LogicalKeyboardKey, MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_draw/wo_draw.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wx_dart/wx_dart.dart';

late WxDrawFrame _frame;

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

  testWidgets('arranging, gradients, PDF, programs', (WidgetTester tester) async {
    final Directory folder = Directory.systemTemp.createTempSync('wo_arrange_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    final String? pictures = Platform.environment['PICTURES'];
    Future<void> settle([int times = 3]) async {
      for (int i = 0; i < times; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> picture(String name) async {
      if (pictures == null) return;
      final RenderView view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final ui.Image image = await (view.layer! as OffsetLayer).toImage(Offset.zero & tester.view.physicalSize);
      final ByteData data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$pictures/$name.png').writeAsBytesSync(data.buffer.asUint8List());
    }

    // (the frames go on while something is waited for)
    Future<T> waitFor<T>(Future<T> what) async {
      bool isDone = false;
      final Future<T> result = what.whenComplete(() => isDone = true);
      for (int i = 0; i < 200 && !isDone; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return result;
    }

    await tester.binding.setSurfaceSize(const Size(1500, 900));
    _App().run();
    await settle(8);
    final WxDrawFrame frame = _frame;
    final WoDrawing drawing = frame.history.drawing;
    void run(String id, [Map<String, Object?> params = const <String, Object?>{}]) =>
        frame.commands.executeById(id, params);
    bool isEnabled(String id) => frame.commands.find(id)!.isEnabled;
    Future<Map<String, Object?>> call(String id,
        [Map<String, Object?> params = const <String, Object?>{}, WoGrant grant = WoGrant.edit]) async {
      final WoCommandResult result = await waitFor(frame.commands.call(id, params, grant: grant));
      expect(result.error, isNull, reason: result.message);
      return result.data;
    }

    // drawn by a program, seen at once
    await call('drawing.insert', <String, Object?>{
      'svg': '<rect x="20" y="20" width="100" height="60" fill="#ff0000"/>'
          '<ellipse cx="200" cy="120" rx="50" ry="30" fill="#00b050" stroke="#000000" stroke-width="3"/>'
          '<rect x="300" y="200" width="60" height="80" fill="#0070c0"/>'
          '<text x="200" y="270" font-family="Arial" font-size="24" text-anchor="middle">Größe → 5</text>',
    });
    await settle(6);
    final List<WoDrawingElement> shapes = drawing.root.elements.toList();
    final WoDrawingElement red = shapes[0], green = shapes[1], blue = shapes[2], text = shapes[3];

    expect((isEnabled('draw.front'), isEnabled('draw.group'), isEnabled('draw.gradient')), (false, false, false));
    run('edit.select_all');
    expect(frame.selection, hasLength(4));
    run('draw.align_left');
    expect(drawing.boundsOf(blue)!.left, closeTo(20, 1e-6));
    run('edit.undo');
    run('draw.distribute_down');
    run('edit.undo');
    expect(drawing.boundsOf(blue)!.left, 300);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle();
    final WoDrawingElement group = frame.selection.single;
    expect((group.name, group.elements.length, drawing.root.elements.length), ('g', 4, 1));
    expect(isEnabled('draw.ungroup'), isTrue);
    await picture('group');
    run('draw.ungroup');
    expect(frame.selection, hasLength(4));
    expect(drawing.root.elements.first, same(red));

    // a gradient, chosen in the dialog
    run('edit.deselect');
    frame.history.apply(WoSetStyle(<WoDrawingElement>[red], const <String, String?>{'fill': '#ffc000'}));
    run('edit.select_all');
    run('draw.choose_gradient');
    await settle(6);
    await picture('gradient_dialog');
    // a click in the middle of the strip adds a colour, whose opacity is typed
    final Finder fields = find.byType(EditableText);
    final Offset place = tester.getTopLeft(find.text('A click on the strip adds a colour.'));
    await tester.tapAt(place + const Offset(72 + 12 + 140, -16 - 36 - 10), kind: ui.PointerDeviceKind.mouse);
    await settle();
    final List<EditableText> shown = tester.widgetList<EditableText>(fields).toList();
    expect(shown.reversed.take(2).map((EditableText f) => f.controller.text), <String>['100', '50']);
    await tester.enterText(fields.last, '40');
    await settle();
    await picture('gradient_stop');
    await tester.tap(find.text('Ok'));
    await settle(4);
    WoDrawingPaint fill(WoDrawingElement e) => drawing.styleOf(e).fill;
    final WoGradientPaint paint = fill(red) as WoGradientPaint;
    expect(paint.stops.last.$1, const WoColour(0xff, 0xc0, 0));
    expect((paint.stops.length, paint.stops[1].$2, paint.stops[1].$1.alpha, paint.angle), (3, 0.5, 102, 90));
    expect(fill(green), isA<WoGradientPaint>());
    expect(fill(text), isA<WoColourPaint>());
    await picture('gradient');
    run('draw.fill', <String, Object?>{'colour': '#ffffff'});
    expect(drawing.write(), isNot(contains('linearGradient')));
    run('edit.undo');

    // a single element is aligned with the drawing
    run('edit.deselect');
    await call('drawing.arrange', <String, Object?>{'elements': '1', 'action': 'align_centre'});
    expect(drawing.boundsOf(red)!.centre.x, closeTo(200, 1e-6));
    await settle(4);

    // what a program sees
    final Map<String, Object?> seen = await call('drawing.picture', <String, Object?>{'zoom': 200}, WoGrant.read);
    final Uint8List png = base64Decode(seen['png']! as String);
    final WoImage image = WoImage.readPng(png);
    expect((image.width, image.height), (800, 600));
    expect(image.pixel(2, 2), WoColour.white);
    expect(image.pixel(400, 42), isNot(WoColour.white));
    if (pictures != null) File('$pictures/agent.png').writeAsBytesSync(png);

    // the PDF: vectors, and a text that can be searched in embedded fonts
    final WoGrant files = WoGrant(WoAccess.files, folders: <WoFolder>[(place: 'computer', path: folder.path)]);
    await call('drawing.export_to', <String, Object?>{'path': '${folder.path}/plan.pdf'}, files);
    final Uint8List pdf = File('${folder.path}/plan.pdf').readAsBytesSync();
    final String source = latin1.decode(pdf);
    expect(source, startsWith('%PDF'));
    expect(source, contains('/MediaBox [0 0 300 225]'));
    expect(source, contains('/ShadingType'));
    expect(source, isNot(contains('/Type1')));
    if (pictures != null) File('$pictures/plan.pdf').writeAsBytesSync(pdf);
    await call('drawing.save_to', <String, Object?>{'path': '${folder.path}/plan.svg'}, files);
    expect(frame.history.isModified, isFalse);
    expect(WoDrawing.read(File('${folder.path}/plan.svg').readAsBytesSync())!.items, hasLength(4));

    // a gradient with a shear lies where it should, in spite of the four decimals of a PDF; what
    // has no area is not filled
    final WoDrawing sheared = WoDrawing.parse('<svg xmlns="http://www.w3.org/2000/svg" width="800" height="600">'
        '<linearGradient id="g" gradientUnits="userSpaceOnUse" x1="20" x2="60" gradientTransform="skewX(30)">'
        '<stop stop-color="#f00"/><stop offset="1" stop-color="#00f"/></linearGradient>'
        '<rect x="380" y="20" width="160" height="80" fill="url(#g)"/><path d="M30 330H260" stroke="#000"/></svg>')!;
    final WxPDFUint8ListOutput shearedOutput = WxPDFUint8ListOutput();
    await waitFor(woExportDrawingPdf(frame, sheared, shearedOutput));
    final String page = _pageOf(await shearedOutput.result);
    expect(RegExp(r'^f\*?$', multiLine: true).allMatches(page), hasLength(1));
    WoDrawingMatrix matrix = WoDrawingMatrix.identity;
    final List<WoDrawingPoint> corners = <WoDrawingPoint>[];
    for (final String line in page.substring(0, page.indexOf(RegExp(r'^f\*?$', multiLine: true))).split('\n')) {
      final List<String> parts = line.trim().split(' ');
      final List<double> n = <double>[for (final String p in parts.take(parts.length - 1)) double.tryParse(p) ?? 0];
      if (parts.last == 'cm') matrix = matrix.times(WoDrawingMatrix(n[0], n[1], n[2], n[3], n[4], n[5]));
      if (parts.last == 'm' || parts.last == 'l') corners.add(matrix.apply(n[0], n[1]));
    }
    // (points from the bottom of the page)
    const List<(double, double)> wanted = <(double, double)>[(285, 435), (405, 435), (405, 375), (285, 375)];
    expect(corners, hasLength(4));
    for (int i = 0; i < 4; i++) {
      expect(corners[i].x, closeTo(wanted[i].$1, 0.3));
      expect(corners[i].y, closeTo(wanted[i].$2, 0.3));
    }

    if (Platform.environment['DRAWING'] case final String file when pictures != null) {
      final WoDrawing other = WoDrawing.read(File(file).readAsBytesSync())!;
      final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
      await waitFor(woExportDrawingPdf(frame, other, output, title: 'Test'));
      File('$pictures/test.pdf').writeAsBytesSync(await output.result);
    }

    expect(tester.takeException(), isNull);
    frame.close(true);
  });
}

// The operators of the first page of [pdf].
String _pageOf(Uint8List pdf) {
  final String source = latin1.decode(pdf);
  for (final Match m in RegExp(r'stream\r?\n').allMatches(source)) {
    final int end = source.indexOf('endstream', m.end);
    if (end < 0) break;
    try {
      final String text = latin1.decode(ZLibDecoder().convert(pdf.sublist(m.end, end)));
      if (text.contains(' cm\n')) return text;
    } on FormatException {
      continue;
    }
  }
  return '';
}
