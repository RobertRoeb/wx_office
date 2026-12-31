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

  // A document with an SVG drawing beside the image [png].
  WoDocument withSvg(String content) {
    final WoDocument d = withPicture(png);
    final WoDocxPackage p = d.package;
    p.addPart('word/media/image2.svg',
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2 1">$content</svg>'), contentType: 'image/svg+xml');
    final String id = p.addRelationship(d.mainPart, woRelImage, 'word/media/image2.svg');
    p.setBytes(
        d.mainPart,
        utf8.encode(p.xmlOf(d.mainPart).toXmlString().replaceFirstMapped(
            RegExp('<a:blip ([^>]*?)/>'),
            (Match m) => '<a:blip ${m[1]}><a:extLst><a:ext uri="u"><asvg:svgBlip r:embed="$id" '
                'xmlns:asvg="http://schemas.microsoft.com/office/drawing/2016/SVG/main"/></a:ext></a:extLst></a:blip>')));
    return WoDocument.read(p.save());
  }

  test('SVG drawings', () async {
    const String halves = '<style>.r{fill:#f00}</style><rect class="r" width="1" height="1"/>';
    final WoDocument d = withSvg(halves);
    final WoPicture picture = d.pictureAt(d.paragraphs.first, 0)!;
    int loaded = 0;
    final WoPictureCache cache = WoPictureCache(d, () => loaded++)..beginPaint();
    expect(cache.bitmapFor(picture, const WxSize(20, 10)), isNull);
    await cache.loaded();
    final WxBitmap small = cache.bitmapFor(picture, const WxSize(20, 10))!;
    expect((loaded, small.getWidth(), small.getHeight()), (1, 20, 10));
    final Uint8List pixels = (await small.convertToImage())!.getRGBA();
    expect(pixels.sublist(0, 4), <int>[255, 0, 0, 255]);
    expect(pixels[19 * 4 + 3], 0); // transparent
    // larger: the one before until it is made, then only that
    cache.beginPaint();
    expect(cache.bitmapFor(picture, const WxSize(40, 20)), same(small));
    await cache.loaded();
    expect(cache.bitmapFor(picture, const WxSize(40, 20))!.getWidth(), 40);
    // what is not alike in all ports: the image beside it
    final WoDocument text = withSvg('<text>a</text>');
    final WoPictureCache other = WoPictureCache(text, () {});
    final WoPicture shown = text.pictureAt(text.paragraphs.first, 0)!;
    expect(other.bitmapFor(shown, const WxSize(20, 10)), isNull);
    await other.loaded();
    expect(other.bitmapFor(shown, const WxSize(20, 10))!.getWidth(), 4);
    // not larger than what is sensible
    final WxSize most = woSvgPixels(20000, 10000);
    expect(most.x * most.y, lessThan(16100000));
  });

  test('an SVG drawing that cannot be drawn', () async {
    final WoDocument d = withSvg('<path d="M0 0h2v1z" fill="nocolour"/>');
    final WoPicture picture = d.pictureAt(d.paragraphs.first, 0)!;
    final WoPictureCache cache = WoPictureCache(d, () {});
    cache.bitmapFor(picture, const WxSize(20, 10));
    await cache.loaded();
    expect(cache.bitmapFor(picture, const WxSize(20, 10)), isNotNull);
  });

  Future<String> pdf(WoDocument d) async {
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    expect(await woExportPdf(woLayoutDocument(d).pages, output), isTrue);
    final Uint8List bytes = await output.result;
    return latin1.decode(bytes);
  }

  test('an SVG file to be inserted', () async {
    final WoImageData image = (await woReadPicture(
        utf8.encode('<svg viewBox="0 0 96 48"><rect width="48" height="48" fill="#00f"/></svg>')))!;
    expect((image.format, image.width, image.height, image.dpi), (WoImageFormat.png, 384, 192, 384));
    final Uint8List pixels = (await (await woDecodeImage(image.bytes))!.convertToImage())!.getRGBA();
    expect(pixels.sublist(0, 4), <int>[0, 0, 255, 255]);
    expect(pixels[383 * 4 + 3], 0);
    final WoDocument d = WoDocument.blank();
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(image)));
    expect(d.pictureAt(d.paragraphs.first, 0)!.svgPart, 'word/media/image2.svg');
    expect((await woReadPicture(png))!.svg, isNull);
    expect(await woReadPicture(utf8.encode('<svg/>')), isNull);
    final WoImageData large = (await woReadPicture(utf8.encode('<svg viewBox="0 0 5000 100"><path d="M0 0h9v9z"/></svg>')))!;
    expect((large.width, large.height), (2000, 40));
  });

  test('an SVG drawing in a PDF', () async {
    final WoDocument d = withSvg('<rect width="1" height="1"/>');
    final WoObject o = d.paragraphs.first.runs.expand((WoRun r) => r.objects).single;
    final int width = (o.width! * 300 / 1440).ceil();
    expect(await pdf(d), contains('/Subtype /Image /Width $width '));
  });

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
