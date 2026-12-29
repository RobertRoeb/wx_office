// The chat and the comments with a large text size of the system: what is drawn
// has the size it was measured with. Needs the Flutter port.

import 'dart:io';
import 'dart:typed_data' show Float64List;
import 'dart:ui' show Canvas, Offset, Paragraph, Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter/widgets.dart' show CustomPaint, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_writer/src/window/comments_panel.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    frame = WxMainFrame()..show();
    return true;
  }
}

// Keeps the heights of the texts that are drawn (the texts themselves belong
// to wxDart).
class _TextCanvas implements Canvas {
  final List<double> heights = <double>[];

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) => heights.add(paragraph.height);

  // not moved or scaled
  @override
  Float64List getTransform() => Float64List.fromList(<double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

// The painter of the window of the class [name].
WxCustomPainter _painter(String name) => find
    .byType(CustomPaint)
    .evaluate()
    .map((Element e) => (e.widget as CustomPaint).painter)
    .whereType<WxCustomPainter>()
    .firstWhere((WxCustomPainter p) => '${p.window.runtimeType}' == name);

// Lets the window of the class [name] paint, and compares its lines with the
// size of its text.
void _check(String name) {
  final WxCustomPainter painter = _painter(name);
  final WxSize size = painter.window.getClientSize();
  final _TextCanvas canvas = _TextCanvas();
  painter.paint(canvas, Size(size.x.toDouble(), size.y.toDouble()));
  expect(canvas.heights, isNotEmpty, reason: name);
  for (final double height in canvas.heights) {
    expect(height, closeTo(painter.window.getTextExtent('Ag').y, 1), reason: name);
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lines are drawn as large as they are measured', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final Directory folder = Directory.systemTemp.createTempSync('wo_text_scale_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(wxTheApp.getTextScale(), closeTo(1.5, 0.01));

    frame.commands.executeById('view.agent_panel');
    await tester.pump(const Duration(milliseconds: 500));
    _check('_ChatLog');

    final WoDocument d = frame.document.document;
    frame.document.history.apply(WoInsertText(d.paragraphs.first, 0, 'one two'));
    final WoTextPoint start = (paragraph: d.paragraphs.first, offset: 0);
    frame.document.history.apply(WoAddComment(start, (paragraph: d.paragraphs.first, offset: 3), 'words ' * 40,
        author: (name: 'A', initials: 'A'), date: DateTime(2026)));
    frame.commands.executeById('review.pane');
    await tester.pump(const Duration(milliseconds: 500));
    (_painter('_CommentList').window.getParent() as WxCommentsPanel).documentChanged();
    await tester.pump(const Duration(milliseconds: 500));
    _check('_CommentList');
    // (its timers end with it)
    frame.close(true);
  });
}
