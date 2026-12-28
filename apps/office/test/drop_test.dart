// Text and pictures dropped from other windows and programs. Needs the
// Flutter port (see pdf_export_test.dart).

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/text_edits.dart';
import 'package:wo_writer/src/window/clipboard_data.dart';
import 'package:wx_dart/wx_dart.dart';

void main() {
  final TestDefaultBinaryMessengerBinding binding = TestWidgetsFlutterBinding.ensureInitialized();
  late WoDocument document;
  late WoHistory history;

  setUp(() {
    document = WoDocument.blank();
    document.apply(WoInsertText(document.paragraphs.first, 0, 'one two'));
    history = WoHistory(document);
  });

  // drops at the offset of the first paragraph, the caret is at the start
  WoTextSelection? drop(int offset, {WoFragment? fragment, String text = ''}) {
    final WoTextMap map = WoTextMap(woLayoutDocument(document).pages);
    final WoParagraph p = document.paragraphs.first;
    final WoTextPosition start = WoTextPosition(p, 0);
    return woDropData(history, (map: map, anchor: start, caret: start), WoTextPosition(p, offset),
        fragment: fragment, text: text);
  }

  List<String> texts() => <String>[for (final WoParagraph p in document.paragraphs) p.text];

  String selected(WoTextSelection s) => s.anchor.paragraph == s.caret.paragraph
      ? s.caret.paragraph.text.substring(s.anchor.offset, s.caret.offset)
      : '${s.anchor.paragraph.text.substring(s.anchor.offset)}\n${s.caret.paragraph.text.substring(0, s.caret.offset)}';

  test('text with the spaces around words, one undo step', () {
    expect(selected(drop(3, text: 'new')!), 'new');
    expect(texts(), <String>['one new two']);
    history.undo();
    expect(texts(), <String>['one two']);
    expect(selected(drop(7, text: '!')!), '!');
    expect(texts(), <String>['one two!']);
    expect(drop(0), isNull);
  });

  test('lines become paragraphs, all of them selected', () {
    final WoTextSelection after = drop(4, text: 'a\r\nb')!;
    expect(texts(), <String>['one a', 'btwo']);
    expect(selected(after), 'a\nb');
    expect(document.paragraphs.contains(after.anchor.paragraph), isTrue);
    history.undo();
    final WoTextSelection empty = drop(4, text: '\nb')!;
    expect(texts(), <String>['one ', 'btwo']);
    expect(selected(empty), '\nb');
    expect(document.paragraphs.contains(empty.anchor.paragraph), isTrue);
  });

  test('a fragment', () {
    final WoDocument other = WoDocument.blank();
    final WoParagraph p = other.apply(WoInsertText(other.paragraphs.first, 0, 'bold')).caret.paragraph;
    other.apply(WoFormatText((paragraph: p, offset: 0), (paragraph: p, offset: 4), const WoCharacterFormat(bold: true)));
    final WoParagraph q = other.paragraphs.first;
    final WoFragment fragment = other.copyFragment((paragraph: q, offset: 0), (paragraph: q, offset: 4));
    expect(selected(drop(4, fragment: fragment)!), 'bold');
    expect(texts(), <String>['one bold two']);
  });

  test('a place that is not in the document any more', () {
    final WoTextMap map = WoTextMap(woLayoutDocument(document).pages);
    final WoParagraph p = document.paragraphs.first;
    final WoTextPosition start = WoTextPosition(p, 0);
    final WoTextPosition gone = WoTextPosition(WoDocument.blank().paragraphs.first, 0);
    expect(woDropData(history, (map: map, anchor: start, caret: start), gone, text: 'x'), isNull);
  });

  test('the drop target takes the best format, again and again', () async {
    // the clipboard gives the data as a drop would
    String? system;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') system = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return call.method == 'Clipboard.getData' ? <String, Object?>{'text': system} : null;
    });
    final WoTextReceiver received = WoTextReceiver(formats: WoTextFormats.dropped);
    Future<(String, String?)> receive(WxDataObject data) async {
      final WxClipboard clipboard = wxGetClipboard()..open();
      clipboard.setData(data);
      expect(await clipboard.getDataAsync(received.data), isTrue);
      clipboard.close();
      final String text = received.text;
      return (text, (await received.read())?.text);
    }

    expect(await receive(WxTextDataObject('plain')), ('plain', null));
    expect(
        await receive(WxDataObjectComposite()
          ..add(WxHTMLDataObject('<p>a <b>b</b></p>'))
          ..add(WxTextDataObject('a b'))),
        ('', 'a b'));
    final WoParagraph p = document.paragraphs.first;
    final WoFragment fragment = document.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 3));
    expect(await receive(woTextData('one', fragment)), ('', 'one'));
    expect(await receive(WxTextDataObject('again')), ('again', null));
  });

  test('dropped files come before everything but the own format', () async {
    String? system;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') system = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return call.method == 'Clipboard.getData' ? <String, Object?>{'text': system} : null;
    });
    final WoTextReceiver received = WoTextReceiver(formats: WoTextFormats.dropped);
    final WxClipboard clipboard = wxGetClipboard()..open();
    clipboard.setData(WxDataObjectComposite()
      ..add(WxHTMLDataObject('<img src="a.png">'))
      ..add(WxTextDataObject('a.png'))
      ..add(WxFileDataObject()
        ..addFile('/tmp/a.png')
        ..addFile('/tmp/b.docx')));
    expect(await clipboard.getDataAsync(received.data), isTrue);
    expect(<String>[for (final WxFileStoreFile file in received.files) file.name], <String>['a.png', 'b.docx']);
    expect(received.text, '');
    expect(await received.read(), isNull);
    // and none of them with the next drop
    clipboard.setData(WxDataObjectComposite()..add(WxHTMLDataObject('<p>x</p>'))..add(WxTextDataObject('x')));
    expect(await clipboard.getDataAsync(received.data), isTrue);
    expect(received.files, isEmpty);
    clipboard.close();
  });

  test('pictures are inserted one after the other, one undo step', () {
    final WoTextMap map = WoTextMap(woLayoutDocument(document).pages);
    final WoTextPosition start = WoTextPosition(document.paragraphs.first, 0);
    final WoImageData red = WoImageData.fromPixels(2, 1, Uint8List.fromList(<int>[255, 0, 0, 255, 255, 0, 0, 255]));
    final WoImageData blue = WoImageData.fromPixels(1, 1, Uint8List.fromList(<int>[0, 0, 255, 255]));
    WoTextSelection? drop(WoTextPosition to, List<WoImageData> images) =>
        woDropPictures(history, (map: map, anchor: start, caret: start), to, images);

    final WoTextSelection after = drop(WoTextPosition(document.paragraphs.first, 4), <WoImageData>[red, blue])!;
    expect(texts(), <String>['one \uFFFC\uFFFCtwo']);
    expect(selected(after), '\uFFFC\uFFFC');
    expect(document.paragraphs.contains(after.anchor.paragraph), isTrue);
    history.undo();
    expect(texts(), <String>['one two']);
    expect(history.canUndo, isFalse);
    expect(drop(start, <WoImageData>[]), isNull);
    expect(drop(WoTextPosition(WoDocument.blank().paragraphs.first, 0), <WoImageData>[red]), isNull);
  });

  test('a dropped file is read through its store', () async {
    final Directory folder = Directory.systemTemp.createTempSync('wxoffice_drop');
    addTearDown(() => folder.deleteSync(recursive: true));
    final File file = File('${folder.path}/letter.docx')..writeAsBytesSync(<int>[1, 2, 3]);
    final WxFileDataObject data = WxFileDataObject()..addFile(file.path);
    final WxFileStoreFile dropped = data.getStoreFiles().single;
    expect(dropped.name, 'letter.docx');
    expect(await dropped.read(), <int>[1, 2, 3]);
  });
}
