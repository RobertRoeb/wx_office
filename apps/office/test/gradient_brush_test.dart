// Gradients as brushes of WxGraphicsContext, on the screen and in a PDF. Needs
// the Flutter port (see pdf_export_test.dart).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wx_dart/wx_dart.dart';

class _App extends WxApp {
  @override
  bool onInit() {
    WxFrame(null, -1, 'gradients').show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  test('stops are ordered between the start and the end', () {
    final WxGraphicsGradientStops stops = WxGraphicsGradientStops(wxRED, wxBLUE)
      ..add(wxGREEN, 0.7)
      ..add(wxYELLOW, 0.3)
      ..add(wxCYAN, 0.7)
      ..add(wxWHITE, 0)
      ..add(wxBLACK, 1);
    expect(<WxColour>[for (int i = 0; i < stops.getCount(); i++) stops.item(i).getColour()],
        <WxColour>[wxRED, wxWHITE, wxYELLOW, wxGREEN, wxCYAN, wxBLACK, wxBLUE]);
    expect((stops.getStartColour(), stops.getEndColour()), (wxRED, wxBLUE));
  });

  testWidgets('gradient brushes', (WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => Directory.systemTemp.path);
    _App().run();
    await tester.pump(const Duration(seconds: 1));

    // the colours of a square of 101 pixels filled with the brush
    Future<List<int> Function(int x, int y)> filled(void Function(WxGraphicsContext gc) setBrush) async {
      final WxMemoryDC dc = WxMemoryDC(102, 102);
      final WxGraphicsContext gc = WxGraphicsContext.fromMemoryDC(dc);
      gc.setPen(wxTRANSPARENT_PEN);
      gc.setBrush(wxWHITE_BRUSH);
      gc.drawRectangle(-1, -1, 104, 104);
      setBrush(gc);
      gc.drawRectangle(-1, -1, 104, 104);
      gc.flush();
      final WxBitmap bitmap = dc.getBitmap();
      await bitmap.waitUntilOk();
      final Uint8List pixels = (await bitmap.convertToImage())!.getRGBA();
      return (int x, int y) => pixels.sublist((y * 102 + x) * 4, (y * 102 + x) * 4 + 3);
    }

    Matcher colour(int r, int g, int b) =>
        equals(<Matcher>[closeTo(r, 4), closeTo(g, 4), closeTo(b, 4)]);

    final WxGraphicsGradientStops stops = WxGraphicsGradientStops(wxRED, wxBLUE)
      ..add(wxWHITE, 0.5)
      ..add(wxBLACK, 0.5);
    final List<int> Function(int, int) linear =
        await filled((WxGraphicsContext gc) => gc.setBrushWithLinearGradient(20, 0, 80, 0, stops));
    expect(linear(5, 50), colour(255, 0, 0)); // goes on with the first colour
    expect(linear(35, 50), colour(255, 128, 128));
    expect(linear(47, 50), colour(255, 230, 230));
    expect(linear(53, 50), colour(0, 0, 26)); // behind the sharp edge
    expect(linear(95, 50), colour(0, 0, 255));

    final List<int> Function(int, int) radial = await filled((WxGraphicsContext gc) =>
        gc.setBrushWithRadialGradient(30, 50, 50, 50, 40, WxGraphicsGradientStops(wxBLACK, wxWHITE)));
    // the circle goes from 10 to 90, the start is at 30
    expect(radial(30, 50), colour(0, 0, 0));
    expect(radial(20, 50), colour(128, 128, 128));
    expect(radial(60, 50), colour(128, 128, 128));
    expect(radial(95, 50), colour(255, 255, 255));

    // opacity; and the brush before, which was transparent, does not matter
    final List<int> Function(int, int) fading = await filled((WxGraphicsContext gc) => gc
      ..setBrush(wxTRANSPARENT_BRUSH)
      ..setBrushWithLinearGradient(0, 0, 100, 0, WxGraphicsGradientStops(wxBLACK, WxColour(0, 0, 0, alpha: 0))));
    expect(fading(50, 50), colour(128, 128, 128));

    // no length: the last colour; and a brush after a gradient
    final List<int> Function(int, int) none =
        await filled((WxGraphicsContext gc) => gc.setBrushWithLinearGradient(9, 9, 9, 9, stops));
    expect(none(50, 50), colour(0, 0, 255));
    final List<int> Function(int, int) after = await filled((WxGraphicsContext gc) => gc
      ..setBrushWithLinearGradient(0, 0, 100, 0, stops)
      ..setBrush(WxBrush(wxGREEN)));
    expect(after(50, 50), colour(0, 255, 0));

    // the PDF
    Future<String> pdfOf(void Function(WxGraphicsContext gc) draw) async {
      final WxPDFUint8ListOutput out = WxPDFUint8ListOutput();
      await WxPDFGraphicsContext(out).generate(
          pageCount: 1,
          paperSizeForPage: (int i) => const WxPDFPaperSize('', 200, 100),
          renderPage: (WxPDFGraphicsContext gc, int i) => draw(gc));
      return latin1.decode(await out.result);
    }

    final String plain = await pdfOf((WxGraphicsContext gc) => gc
      ..setBrushWithLinearGradient(20, 0, 80, 0, stops)
      ..scale(2, 2)
      ..drawRectangle(0, 0, 50, 50)
      ..drawRectangle(1, 1, 50, 50));
    // a pattern with the transformation at the time of drawing, used twice
    expect(plain, contains('/Pattern cs /P1 scn\n0 0 50 50 re\nf*\n1 1 50 50 re\nf*\n'));
    expect(plain, contains('/Matrix [2 0 0 -2 0 100] /Shading << /ShadingType 2 /ColorSpace /DeviceRGB /Coords [20 0 80 0]'));
    expect(plain, contains('/Bounds [0.5]'));
    expect(plain, isNot(contains('/SMask')));

    final String masked = await pdfOf((WxGraphicsContext gc) => gc
      ..setPen(wxBLACK_PEN)
      ..setBrushWithRadialGradient(
          30, 50, 50, 50, 40, WxGraphicsGradientStops(wxBLACK, WxColour(0, 0, 0, alpha: 0)))
      ..drawRectangle(0, 0, 50, 50));
    // the opacity is a mask, which does not apply to the pen
    expect(masked, contains('/SMask << /Type /Mask /S /Luminosity /G'));
    expect(masked, contains('/ShadingType 3 /ColorSpace /DeviceGray /Coords [30 50 0 50 50 40]'));
    expect(masked, matches(RegExp(r'q\n/GS1 gs\n/Pattern cs /P1 scn\n[^Q]*f\*\nQ\n[^q]*S\n')));

    // a gradient as the pen
    final String pen = await pdfOf((WxGraphicsContext gc) => gc
      ..setPenWithRadialGradient(9, 9, 9, 9, 5, wxRED, wxBLUE)
      ..strokeLine(0, 0, 50, 50));
    expect(pen, contains('/Pattern CS /P1 SCN\n'));
    expect(pen, contains('/C0 [0 0 1] /C1 [1 0 0]')); // the inner colour first
    await tester.pump();
  });
}
