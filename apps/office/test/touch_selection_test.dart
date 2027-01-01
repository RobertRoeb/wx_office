// The handles of the selection in touch mode: dragged within the text, past the
// other one, and where the windows over them are. Needs the Flutter port, where
// the mouse drags them.

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_writer/src/view/selection_handle.dart';
import 'package:wo_writer/src/window/document_session.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame _frame;

class _App extends WxApp {
  @override
  bool isTouch() => true;

  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxMainFrame()..show();
    return true;
  }
}

WxDocumentView _view() => (find
        .byType(CustomPaint)
        .evaluate()
        .expand((Element e) => <CustomPainter?>[(e.widget as CustomPaint).painter, (e.widget as CustomPaint).foregroundPainter])
        .whereType<WxCustomPainter>()
        .firstWhere((WxCustomPainter p) => p.window is WxDocumentView))
    .window as WxDocumentView;

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('handles of the selection', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_touch_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    _App().run();
    await settle();
    final WoDocument d = WoDocument.blank();
    const String text = 'one two three four five six';
    d.apply(WoInsertText(d.paragraphs.first, 0, text));
    _frame.setDocument(WoDocumentSession.recovered(d, 'touch'));
    await settle();
    final WxDocumentView view = _view()..touchHandles = true;
    final WoParagraph p = d.paragraphs.first;
    String selected() {
      final WoTextSelection s = _frame.selection!;
      final List<int> ends = <int>[s.anchor.offset, s.caret.offset]..sort();
      return text.substring(ends.first, ends.last);
    }

    Future<List<WxSelectionHandle>> select(int from, int to) async {
      _frame.select((anchor: (paragraph: p, offset: from), caret: (paragraph: p, offset: to)));
      await settle();
      return view.selectionHandles;
    }

    // drags [handle] by [dx] pixels
    Future<void> drag(WxSelectionHandle handle, int dx) async {
      final WxPoint at = handle.clientToScreen(WxPoint(handle.getSize().x ~/ 2, handle.getSize().y ~/ 2));
      final Offset from = Offset(at.x.toDouble(), at.y.toDouble());
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 20));
      await mouse.moveTo(from + Offset(dx / 2, 0));
      await tester.pump(const Duration(milliseconds: 20));
      await mouse.moveTo(from + Offset(dx.toDouble(), 0));
      await tester.pump(const Duration(milliseconds: 20));
      await mouse.up();
      await settle();
    }

    // none without a selection
    expect((await select(5, 5)), isEmpty);

    // below the two ends of the word, without covering each other
    List<WxSelectionHandle> handles = await select(4, 7);
    expect(handles, hasLength(2));
    final WxPoint start = handles[0].getPosition();
    final WxPoint end = handles[1].getPosition();
    expect(start.y, end.y);
    expect(start.x + handles[0].getSize().x, lessThanOrEqualTo(end.x + 1));

    // the end to the right, then past the start: the other end stays
    await drag(handles[1], 60);
    expect(selected(), startsWith('two '));
    expect(selected().length, greaterThan(5));
    expect(handles[1].getPosition().x, greaterThan(end.x));
    handles = await select(8, 13);
    await drag(handles[1], -500);
    expect(selected(), 'one two ');
    // the start to the left and to the right
    handles = await select(8, 13);
    await drag(handles[0], -500);
    expect(selected(), 'one two three');
    handles = await select(8, 13);
    await drag(handles[0], 10);
    expect(selected(), endsWith('ree'));

    // hidden again
    handles = await select(3, 3);
    expect(handles, isEmpty);

    _frame.close(true);
  });
}
