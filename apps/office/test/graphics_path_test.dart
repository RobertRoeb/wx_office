// Curves and fill rules of WxGraphicsPath, on the screen and in a PDF. Needs
// the Flutter port (see pdf_export_test.dart).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wx_dart/wx_dart.dart';

class _App extends WxApp {
  @override
  bool onInit() {
    WxFrame(null, -1, 'paths').show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('curves and fill rules', (WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => Directory.systemTemp.path);
    _App().run();
    await tester.pump(const Duration(seconds: 1));

    // whether the pixel at (x, y) of a filled path is black
    Future<bool Function(int x, int y)> filled(void Function(WxGraphicsPath path) build,
        {int fillStyle = wxODDEVEN_RULE}) async {
      final WxMemoryDC dc = WxMemoryDC(100, 100);
      final WxGraphicsContext gc = WxGraphicsContext.fromMemoryDC(dc);
      gc.setPen(wxTRANSPARENT_PEN);
      gc.setBrush(wxWHITE_BRUSH);
      gc.drawRectangle(0, 0, 100, 100);
      gc.setBrush(wxBLACK_BRUSH);
      final WxGraphicsPath path = gc.createPath();
      build(path);
      gc.fillPath(path, fillStyle: fillStyle);
      gc.flush();
      final WxBitmap bitmap = dc.getBitmap();
      await bitmap.waitUntilOk();
      final Uint8List pixels = (await bitmap.convertToImage())!.getRGBA();
      return (int x, int y) => pixels[(y * 100 + x) * 4] < 128;
    }

    // the curve reaches y = 90 - 3/4 * 80 = 30 in the middle
    final bool Function(int, int) cubic = await filled((WxGraphicsPath p) => p
      ..moveTo(10, 90)
      ..addCurveToPoint(10, 10, 90, 10, 90, 90)
      ..closeSubpath());
    expect((cubic(50, 26), cubic(50, 34), cubic(12, 30)), (false, true, false));

    // and this one y = 90 - 1/2 * 80 = 50
    final bool Function(int, int) quadratic = await filled((WxGraphicsPath p) => p
      ..moveTo(10, 90)
      ..addQuadCurveToPoint(50, 10, 90, 90)
      ..closeSubpath());
    expect((quadratic(50, 46), quadratic(50, 54)), (false, true));

    // without a current position: from the first control point, not from 0,0
    final bool Function(int, int) loose =
        await filled((WxGraphicsPath p) => p..addCurveToPoint(20, 90, 50, 10, 80, 90));
    expect((loose(50, 80), loose(12, 50)), (true, false));

    void rings(WxGraphicsPath p) => p
      ..addCircle(50, 50, 40)
      ..addCircle(50, 50, 20);
    expect((await filled(rings))(50, 50), isFalse);
    expect((await filled(rings, fillStyle: wxWINDING_RULE))(50, 50), isTrue);

    final WxPDFUint8ListOutput out = WxPDFUint8ListOutput();
    await WxPDFGraphicsContext(out).generate(
        pageCount: 1,
        renderPage: (WxPDFGraphicsContext gc, int i) {
          final WxGraphicsPath path = gc.createPath();
          path
            ..moveTo(0, 0)
            ..addCurveToPoint(1, 2, 3, 4, 6, 0)
            ..addQuadCurveToPoint(9, 3, 12, 0);
          gc
            ..setPen(wxBLACK_PEN)
            ..setBrush(wxBLACK_BRUSH)
            ..strokePath(path)
            ..fillPath(path)
            ..fillPath(path, fillStyle: wxWINDING_RULE)
            ..drawPath(path)
            ..drawPath(path, fillStyle: wxWINDING_RULE);
        });
    const String curves = '0 0 m\n1 2 3 4 6 0 c\n8 2 10 2 12 0 c\n';
    final String pdf = latin1.decode(await out.result);
    for (final String operator in <String>['S', 'f*', 'f', 'B*', 'B']) {
      expect(pdf, contains('$curves$operator\n'));
    }
    await tester.pump();
  });
}
