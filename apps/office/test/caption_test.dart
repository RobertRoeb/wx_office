// The commands for captions in the window: with a picture in the line, a
// floating one and the dialog. Needs the Flutter port.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/window/document_session.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxMainFrame()..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('captions', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_caption_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> run(String id, [Map<String, Object?> params = const <String, Object?>{}]) async {
      _frame.commands.executeById(id, params);
      await settle();
    }

    _App().run();
    await settle();
    final WoDocument d = WoDocument.blank();
    final Uint8List png = WoImage(200, 100).writePng();
    d.apply(WoInsertText(d.paragraphs.first, 0, 'ab'));
    d.apply(WoInsertFragment(d.paragraphs.first, 1, WoFragment.picture(WoImageData.read(png)!)));
    _frame.setDocument(WoDocumentSession.recovered(d, 'caption'));
    await settle();
    List<String> texts() => <String>[for (final WoParagraph p in d.withTextBoxes(d.paragraphs)) p.text];
    void selectPicture() {
      final WoParagraph p = d.paragraphs.first;
      _frame.select((anchor: (paragraph: p, offset: 1), caret: (paragraph: p, offset: 2)));
    }

    // in the line: a paragraph below it, the caret at its end
    selectPicture();
    await run('references.caption', <String, Object?>{'label': 'Figure', 'text': 'one'});
    expect(texts(), <String>['a${woObjectCharacter}b', 'Figure 1: one']);
    expect((_frame.selection!.caret.paragraph.text, _frame.selection!.caret.offset), ('Figure 1: one', 13));
    await run('edit.undo');
    expect(texts(), <String>['a${woObjectCharacter}b']);

    // floating: a text box below it, as high as its text, and the caret in it
    selectPicture();
    await run('layout.wrap_text', <String, Object?>{'mode': 'square'});
    expect(d.objectAt(d.paragraphs.first, 1)!.floating, isNotNull);
    selectPicture();
    await run('references.caption', <String, Object?>{
      'label': 'Figure',
      'text': 'a text that is much too long for one line below this picture',
    });
    expect(_frame.state.inTextBox, isTrue);
    expect(_frame.selection!.caret.paragraph.text, startsWith('Figure 1: a text'));
    final WoPlacedTextBox box = woLayoutDocument(d).pages.first.textBoxes().single;
    expect(box.content.lines.length, greaterThan(1));
    expect(box.area.height, greaterThan(400));
    await run('edit.undo');
    expect(texts(), hasLength(1));

    // nothing to put right is no step to undo
    selectPicture();
    await run('references.caption', <String, Object?>{'label': 'Figure'});
    expect(texts().last, 'Figure 1');
    final int version = _frame.document.history.version;
    await run('references.captions_update');
    expect(_frame.document.history.version, version);

    // a program is refused the dialog
    expect((await _frame.commands.call('references.caption', const <String, Object?>{}, grant: WoGrant.edit)).error,
        WoCommandError.needsUser);

    // (not closed here: wxDart Flutter still draws the text fields of a dialog
    // that fades out after they were destroyed, which the test framework reports)
    selectPicture();
    await run('references.caption');
    expect(find.text('Position'), findsOneWidget);
    _frame.close(true);
  });
}
