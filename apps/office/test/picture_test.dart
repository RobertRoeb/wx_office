// Pictures: decoding, the PDF export and the clipboard. Needs the Flutter
// port (see pdf_export_test.dart). With PDF_IN and PDF_OUT, the document of
// that name is exported there.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/view/pictures.dart';
import 'package:wo_writer/src/window/clipboard_data.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

void main() {
  final TestDefaultBinaryMessengerBinding binding = TestWidgetsFlutterBinding.ensureInitialized();
  String? system;
  final Uint8List rgba = Uint8List.fromList(<int>[
    for (int i = 0; i < 12; i++) ...<int>[i * 20, 255 - i, 7, 255],
  ]);
  final Uint8List png = WoImageData.fromPixels(4, 3, rgba).bytes;

  setUp(() {
    system = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') system = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      if (call.method == 'Clipboard.getData') return <String, Object?>{'text': system};
      return null;
    });
  });

  WoDocument withPicture(Uint8List bytes) {
    final WoDocument d = WoDocument.blank();
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.read(bytes)!)));
    return d;
  }

  test('decoding', () async {
    final WxBitmap bitmap = (await woDecodeImage(png))!;
    expect((bitmap.isOk(), bitmap.getWidth(), bitmap.getHeight()), (true, 4, 3));
    expect((await bitmap.convertToImage())!.getRGBA(), rgba);
    expect(await woDecodeImage(null), isNull);
    expect(await woDecodeImage(utf8.encode('no image')), isNull);
    expect(await woDecodeImage(Uint8List.sublistView(png, 0, 45)), isNull);
  });

  test('the cache', () async {
    final WoDocument d = withPicture(png);
    int loaded = 0;
    final WoPictureCache cache = WoPictureCache(d, () => loaded++);
    expect(cache.bitmapOf('word/media/image1.png'), isNull);
    expect(cache.bitmapOf('word/media/none.png'), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(loaded, 1);
    expect(cache.bitmapOf('word/media/image1.png')!.getWidth(), 4);
    expect(cache.bitmapOf('word/media/none.png'), isNull);
  });

  Future<String> pdf(WoDocument d) async {
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    expect(await woExportPdf(woLayoutDocument(d).pages, output), isTrue);
    final Uint8List bytes = await output.result;
    return latin1.decode(bytes);
  }

  test('in a PDF', () async {
    expect(await pdf(withPicture(png)), contains('/Subtype /Image /Width 4 /Height 3 /ColorSpace /DeviceRGB'));
    // a JPEG image goes there as it is
    final Uint8List jpeg = Uint8List.fromList(<int>[
      0xFF, 0xD8, 0xFF, 0xC0, 0, 17, 8, 0, 6, 0, 9, 3, 1, 17, 0, 2, 17, 0, 3, 17, 0, 0xFF, 0xDA, 0, 2, 0xFF, 0xD9, //
    ]);
    final String s = await pdf(withPicture(jpeg));
    expect(s, contains('/Width 9 /Height 6 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode'));
    expect(s, contains(latin1.decode(jpeg)));
    final String? folder = Platform.environment['PIC'];
    if (folder == null) return;
    final String file = await pdf(WoDocument.read(File('$folder/pics.docx').readAsBytesSync()));
    File('$folder/ours.pdf').writeAsBytesSync(latin1.encode(file));
  });

  group('the clipboard', () {
    Future<WoTextReceiver?> receive(WxDataObject data, [WoTextFormats formats = WoTextFormats.all]) async {
      final WxClipboard clipboard = wxGetClipboard()..open();
      clipboard.setData(data);
      await Future<void>.delayed(const Duration(milliseconds: 200)); // the PNG of a bitmap comes later
      final WoTextReceiver? received = await WoTextReceiver.from(clipboard, formats);
      clipboard.close();
      return received;
    }

    Future<WxBitmap> bitmap() async => (await wxLoadBitmapFromData(png))!;

    bool hasPicture(WoFragment? f) => f != null && f.text == woObjectCharacter && f.toXml().contains('<wo:image');

    test('an image alone', () async {
      expect(hasPicture((await receive(WxBitmapDataObject(await bitmap())))!.fragment), isTrue);
      expect(await receive(WxBitmapDataObject(await bitmap()), WoTextFormats.plain), isNull);
    });

    test('an image of a page in a browser', () async {
      WxDataObject data(String html, WxBitmap b) => WxDataObjectComposite()
        ..add(WxHTMLDataObject(html))
        ..add(WxBitmapDataObject(b));
      expect(hasPicture((await receive(data('<img src="https://example.org/a.png">', await bitmap())))!.fragment), isTrue);
      // with text, the text
      final WoTextReceiver text = (await receive(data('<p>text<img src="a.png"></p>', await bitmap())))!;
      expect(text.fragment!.text, 'text');
    });

    test('text goes before an image', () async {
      final WoTextReceiver received = (await receive(WxDataObjectComposite()
        ..add(WxBitmapDataObject(await bitmap()))
        ..add(WxTextDataObject('cells'))))!;
      expect((received.fragment, received.text), (null, 'cells'));
    });

    test('a picture of a document', () async {
      final WoDocument d = withPicture(png);
      final WoParagraph p = d.paragraphs.first;
      final WoFragment fragment = d.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 1));
      final WxDataObject data = woTextData('', fragment, bitmap: await bitmap());
      expect((await receive(data))!.fragment, same(fragment));
      expect(hasPicture((await receive(data, WoTextFormats.standard))!.fragment), isTrue);
      expect(hasPicture((await receive(data, WoTextFormats.picture))!.fragment), isTrue);
    });
  });
}
