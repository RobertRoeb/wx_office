// Formatted text on the clipboard: within a document, into another one, from
// another instance and version of the program. Needs the Flutter port (see
// pdf_export_test.dart).

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_writer/src/window/clipboard_data.dart';
import 'package:wx_dart/wx_dart.dart';

void main() {
  final TestDefaultBinaryMessengerBinding binding = TestWidgetsFlutterBinding.ensureInitialized();
  String? system;
  late WoDocument document;
  late WoFragment fragment;

  setUp(() {
    system = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') system = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      if (call.method == 'Clipboard.getData') return <String, Object?>{'text': system};
      return null;
    });
    document = WoDocument.blank();
    final WoParagraph p = document.paragraphs.first;
    final WoTextPoint end = document.apply(WoInsertText(p, 0, 'a \u00FC bold')).caret;
    final WoParagraph q = end.paragraph;
    document.apply(WoFormatText(
        (paragraph: q, offset: 4), (paragraph: q, offset: 8), const WoCharacterFormat(bold: true)));
    final WoParagraph r = document.paragraphs.first;
    fragment = document.copyFragment((paragraph: r, offset: 2), (paragraph: r, offset: 8));
  });

  bool give(WxDataObject data) {
    final WxClipboard clipboard = wxGetClipboard()..open();
    final bool ok = clipboard.setData(data);
    clipboard.close();
    return ok;
  }

  Future<WoTextReceiver?> receive([WoTextFormats formats = WoTextFormats.all]) async {
    final WoTextReceiver received = WoTextReceiver(formats: formats);
    final WxClipboard clipboard = wxGetClipboard()..open();
    final bool ok = await clipboard.getDataAsync(received.data);
    clipboard.close();
    if (ok) await received.read();
    return ok ? received : null;
  }

  test('formatted text and plain text', () async {
    expect(fragment.toXml(), contains('<w:b/>'));
    expect(give(woTextData('\u00FC bold', fragment)), isTrue);
    expect(system, '\u00FC bold');
    expect((await receive())!.fragment, same(fragment));
    final WoTextReceiver plain = (await receive(WoTextFormats.plain))!;
    expect((plain.fragment, plain.otherFormats, plain.text), (null, null, '\u00FC bold'));
    // another program copies
    system = 'other';
    final WoTextReceiver other = (await receive())!;
    expect((other.fragment, other.otherFormats, other.text), (null, null, 'other'));
  });

  test('HTML', () async {
    // for others
    give(woTextData('\u00FC bold', fragment));
    final WoFragment read = (await receive(WoTextFormats.standard))!.fragment!;
    expect((read.text, read.toXml().contains('<w:b/>')), ('\u00FC bold', true));
    // from others
    give(WxDataObjectComposite()
      ..add(WxHTMLDataObject('<p>a <i>b</i></p><p>c</p>'))
      ..add(WxTextDataObject('a b\nc')));
    final WoTextReceiver other = (await receive())!;
    expect((other.otherFormats, other.fragment!.text), (null, 'a b\nc'));
    expect((await receive(WoTextFormats.plain))!.fragment, isNull);
    // a picture in a page
    give(WxHTMLDataObject('<img src="a.png">'));
    final WoTextReceiver picture = (await receive())!;
    expect((picture.otherFormats, picture.fragment, picture.text), (WoTextFormats.picture, null, ''));
  });

  test('a selection without a fragment', () async {
    give(woTextData('text', fragment));
    give(woTextData('text', null));
    final WoTextReceiver received = (await receive())!;
    expect((received.fragment, received.text), (null, 'text'));
  });

  test('from another instance, and another version', () async {
    WxDataObject from(List<int> bytes) => WxDataObjectComposite()
      ..add(WxCustomDataObject(woFragmentFormat)..setCustomData(Uint8List.fromList(bytes)), preferred: true)
      ..add(WxTextDataObject('plain'));
    woTextData('', null);
    give(from(utf8.encode(fragment.toXml())));
    final WoFragment read = (await receive())!.fragment!;
    expect(read, isNot(same(fragment)));
    expect(read.toXml(), fragment.toXml());
    for (final List<int> bytes in <List<int>>[
      utf8.encode(fragment.toXml().replaceAll('fragment:1', 'fragment:2')),
      <int>[0xFF, 0xFE, 0],
    ]) {
      give(from(bytes));
      final WoTextReceiver received = (await receive())!;
      expect((received.fragment, received.otherFormats), (null, WoTextFormats.standard));
      expect((await receive(WoTextFormats.plain))!.text, 'plain');
    }
  });
}
