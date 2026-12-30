// Pictures: image headers, reading them in documents, copying, inserting,
// HTML, and what is saved.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();

/// A grey PNG image.
Uint8List png(int width, int height, {int? perMetre, int grey = 128}) {
  List<int> chunk(String type, List<int> data) {
    final List<int> content = <int>[...ascii.encode(type), ...data];
    return <int>[..._u32(data.length), ...content, ..._u32(getCrc32(content))];
  }

  return Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    ...chunk('IHDR', <int>[..._u32(width), ..._u32(height), 8, 0, 0, 0, 0]),
    if (perMetre != null) ...chunk('pHYs', <int>[..._u32(perMetre), ..._u32(perMetre), 1]),
    ...chunk('IDAT', const ZLibEncoder().encode(List<int>.generate((width + 1) * height, (int i) => i % (width + 1) == 0 ? 0 : grey))),
    ...chunk('IEND', <int>[]),
  ]);
}

/// The header of a photo.
Uint8List jpeg(int width, int height, {int? orientation, bool big = false}) {
  final ByteData exif = ByteData(26);
  final Endian e = big ? Endian.big : Endian.little;
  exif
    ..setUint16(0, big ? 0x4D4D : 0x4949)
    ..setUint16(2, 42, e)
    ..setUint32(4, 8, e)
    ..setUint16(8, 1, e)
    ..setUint16(10, 0x0112, e)
    ..setUint16(12, 3, e)
    ..setUint32(14, 1, e)
    ..setUint16(18, orientation ?? 1, e);
  return Uint8List.fromList(<int>[
    0xFF, 0xD8, //
    0xFF, 0xE0, 0, 16, ...ascii.encode('JFIF'), 0, 1, 1, 1, 0, 72, 0, 72, 0, 0,
    if (orientation != null) ...<int>[0xFF, 0xE1, 0, 34, ...ascii.encode('Exif'), 0, 0, ...exif.buffer.asUint8List()],
    0xFF, 0xC0, 0, 17, 8, height >> 8, height & 255, width >> 8, width & 255, 3, 1, 17, 0, 2, 17, 0, 3, 17, 0,
    0xFF, 0xDA, 0, 2, 0xFF, 0xD9,
  ]);
}

WoObject objectOf(WoDocument d) =>
    d.paragraphs.expand((WoParagraph p) => p.runs).expand((WoRun r) => r.objects).single;

WoDocument withPicture(Uint8List bytes, {String? description}) {
  final WoDocument d = WoDocument.blank();
  final WoParagraph p = d.paragraphs.first;
  d.apply(WoInsertText(p, 0, 'ab'));
  d.apply(WoInsertFragment(d.paragraphs.first, 1, WoFragment.picture(WoImageData.read(bytes)!, description: description)));
  return d;
}

void main() {
  _replaceTests();
  _placeTests();

  test('image headers', () {
    WoImageData read(Uint8List b) => WoImageData.read(b)!;
    final WoImageData a = read(png(30, 20, perMetre: 5669));
    expect((a.format, a.width, a.height, a.dpi), (WoImageFormat.png, 30, 20, 144));
    expect(read(png(30, 20)).dpi, 96);
    for (final bool big in <bool>[false, true]) {
      final WoImageData photo = read(jpeg(400, 300, orientation: 6, big: big));
      expect((photo.format, photo.width, photo.height, photo.dpi, photo.orientation), (WoImageFormat.jpeg, 400, 300, 72, 6));
      final WoImageData upright = read(photo.bytesToDecode);
      expect((upright.width, upright.orientation), (400, 1));
      expect(photo.orientation, 6);
      expect(read(photo.bytes).orientation, 6);
    }
    final Uint8List gif = Uint8List.fromList(<int>[...ascii.encode('GIF89a'), 5, 1, 7, 0, 0, 0, 0]);
    expect((read(gif).width, read(gif).height), (261, 7));
  });

  test('PNG of pixels', () {
    for (final int alpha in <int>[255, 100]) {
      final Uint8List rgba = Uint8List.fromList(<int>[1, 2, 3, 255, 250, 0, 9, 255, 7, 7, 7, alpha, 0, 0, 0, 255]);
      final Uint8List file = WoImageData.fromPixels(2, 2, rgba).bytes;
      expect((WoImageData.read(file)!.width, WoImageData.read(file)!.height), (2, 2));
      final int length = ByteData.sublistView(file).getUint32(33);
      final List<int> rows = const ZLibDecoder().decodeBytes(file.sublist(41, 41 + length));
      expect(rows, alpha == 255
          ? <int>[1, 1, 2, 3, 249, 254, 6, 1, 7, 7, 7, 249, 249, 249]
          : <int>[1, 1, 2, 3, 255, 249, 254, 6, 0, 1, 7, 7, 7, 100, 249, 249, 249, 155]);
    }
  });

  test('damaged images', () {
    expect(WoImageData.read(Uint8List(0)), isNull);
    expect(WoImageData.read(utf8.encode('<svg/>')), isNull);
    for (final Uint8List whole in <Uint8List>[png(9, 9, perMetre: 100), jpeg(9, 9, orientation: 3)]) {
      for (int n = 0; n < whole.length; n++) {
        WoImageData.read(Uint8List.sublistView(whole, 0, n)); // no exception
      }
    }
  });

  test('inserting', () {
    final Uint8List image = png(96, 48);
    final WoDocument d = withPicture(image, description: 'a "b" & <c>');
    expect(d.paragraphs.single.text, 'a${woObjectCharacter}b');
    final WoDocument read = WoDocument.read(d.save());
    final WoObject o = objectOf(read);
    expect((o.kind, o.width, o.height, o.isFloating), ('drawing', 1440, 720, false));
    expect(o.picture!.part, 'word/media/image1.png');
    expect(read.package.bytesOf(o.picture!.part), image);
    expect(read.package.contentTypeOf(o.picture!.part), 'image/png');
    expect(utf8.decode(read.package.bytesOf('word/document.xml')!), contains('descr="a &quot;b&quot; &amp;'));
    // the same image again: no second file
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.read(png(96, 48))!)));
    expect(d.package.partNames.where((String n) => n.contains('media')), hasLength(1));
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.read(png(96, 48, grey: 3))!)));
    expect(d.package.partNames.where((String n) => n.contains('media')), hasLength(2));
  });

  test('large pictures and photos', () {
    final WoObject wide = objectOf(withPicture(png(3000, 1000)));
    expect((wide.width, wide.height), (9026, 3009));
    final WoObject high = objectOf(withPicture(png(100, 3000)));
    expect(high.height, 13958);
    // lying on its side in the file
    final WoObject photo = objectOf(withPicture(jpeg(400, 300, orientation: 6)));
    expect((photo.picture!.rotation, photo.picture!.isSideways), (90, true));
    expect((photo.width, photo.height), (6000, 8000));
    final WoPicture mirrored = objectOf(withPicture(jpeg(40, 30, orientation: 5))).picture!;
    expect((mirrored.rotation, mirrored.flipHorizontal), (270, true));
  });

  test('in a header', () {
    final WoDocument d = WoDocument.blank();
    final WoParagraph p = d.apply(WoInsertHeaderFooter(0, caret: (paragraph: d.paragraphs.first, offset: 0))).caret.paragraph;
    d.apply(WoInsertFragment(p, 0, WoFragment.picture(WoImageData.read(png(10, 10))!)));
    final WoDocument read = WoDocument.read(d.save());
    final String part = read.sections.first.properties.headerParts['default']!;
    final WoPicture picture = read.headerFooter(part)!.paragraphs.first.runs.expand((WoRun r) => r.objects).single.picture!;
    expect(read.package.bytesOf(picture.part), png(10, 10));
  });

  test('undone and deleted pictures are not saved', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory history = WoHistory(d);
    history.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.read(png(10, 10))!)));
    history.undo();
    WoDocument read = WoDocument.read(d.save());
    expect(read.package.partNames.where((String n) => n.contains('media')), isEmpty);
    expect(read.package.relationshipsOf('word/document.xml').where((WoRelationship r) => r.type == woRelImage), isEmpty);
    expect(utf8.decode(read.package.bytesOf('[Content_Types].xml')!), isNot(contains('media')));
    history.redo();
    read = WoDocument.read(d.save());
    expect(read.package.bytesOf(objectOf(read).picture!.part), png(10, 10));
  });

  test('copying to another document', () {
    final WoDocument d = withPicture(jpeg(400, 300, orientation: 6), description: 'photo');
    final WoParagraph p = d.paragraphs.single;
    final WoFragment copied = d.copyFragment((paragraph: p, offset: 1), (paragraph: p, offset: 3));
    expect(copied.text, '${woObjectCharacter}b');
    for (final WoFragment f in <WoFragment>[copied, WoFragment.fromXml(copied.toXml())]) {
      final WoDocument other = WoDocument.blank();
      other.apply(WoInsertFragment(other.paragraphs.first, 0, f));
      final WoDocument read = WoDocument.read(other.save());
      final WoObject a = objectOf(d), b = objectOf(read);
      expect((b.width, b.height, b.picture!.rotation), (a.width, a.height, 90));
      expect(read.package.bytesOf(b.picture!.part), jpeg(400, 300, orientation: 6));
      expect(utf8.decode(read.package.bytesOf('word/document.xml')!), contains('descr="photo"'));
    }
    // a part without the picture
    final WoFragment text = d.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 1));
    expect((text.text, text.toXml().contains('drawing')), ('a', false));
  });

  test('copying beside an object that is no picture', () {
    final WoDocument d = WoDocument.blank();
    final WoParagraph p = d.paragraphs.single;
    d.apply(WoInsertText(p, 0, 'abcdef'));
    final XmlElement run = d.package.xmlOf('word/document.xml').descendantElements.firstWhere((XmlElement e) => e.name.local == 'r');
    run.children.insert(
        0,
        XmlDocument.parse('<mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006">'
                '<mc:Choice Requires="wps"/><mc:Fallback/></mc:AlternateContent>')
            .rootElement
            .copy());
    final WoParagraph read = WoDocument.read((d..package.markXmlChanged('word/document.xml')).save()).paragraphs.single;
    expect(read.text, '${woObjectCharacter}abcdef');
    final WoFragment f = read.document.copyFragment((paragraph: read, offset: 2), (paragraph: read, offset: 5));
    expect(f.text, 'bcd');
  });

  test('fragments from others', () {
    String fragment(String drawing) => '<wo:fragment xmlns:wo="urn:wxoffice:fragment:1" xmlns:w="$woNsW">'
        '<wo:image key="1">${base64.encode(png(5, 5))}</wo:image><wo:image key="2">AAAA</wo:image><wo:image key="3">?</wo:image>'
        '<w:p><w:r><w:t>a</w:t>$drawing</w:r></w:p></wo:fragment>';
    expect(WoFragment.fromXml(fragment('<w:drawing w:image="1" w:cx="9525" w:cy="9525"/>')).text, 'a$woObjectCharacter');
    for (final String bad in <String>[
      '<w:drawing/>',
      '<w:drawing w:image="1"/>',
      '<w:drawing w:image="1" w:cx="-1" w:cy="5"/>',
      '<w:drawing w:image="1" w:cx="5" w:cy="5" w:rot="x"/>',
      '<w:drawing w:image="1" w:cx="5" w:cy="5" w:crop="1,2"/>',
      '<w:drawing w:image="1" w:cx="5" w:cy="5" w:place="page,,x"/>',
      '<w:drawing w:image="2" w:cx="5" w:cy="5"/>',
      '<w:drawing w:image="3" w:cx="5" w:cy="5"/>',
      '<w:pict/>',
    ]) {
      expect(WoFragment.fromXml(fragment(bad)).text, 'a', reason: bad);
    }
  });

  group('HTML', () {
    String url(Uint8List b) => 'data:image/png;base64,${base64.encode(b)}';

    Future<WoDocument> paste(String html, {Future<Uint8List?> Function(String)? loadImage}) async {
      final WoDocument d = WoDocument.blank();
      d.apply(WoInsertFragment(d.paragraphs.first, 0, (await woFragmentFromHtml(html, loadImage: loadImage))!));
      return d;
    }

    test('writing and reading again', () async {
      final WoDocument d = withPicture(png(96, 48), description: 'x "y"');
      final WoParagraph p = d.paragraphs.single;
      final String html = d.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 3)).toHtml();
      expect(html, contains('<img width="96" height="48" alt="x &quot;y&quot;" src="data:image/png;base64,'));
      final WoDocument read = await paste(html);
      expect(read.paragraphs.first.text, 'a${woObjectCharacter}b');
      final WoObject o = objectOf(read);
      expect((o.width, o.height), (1440, 720));
      expect(read.package.bytesOf(o.picture!.part), png(96, 48));
    });

    test('sizes', () async {
      final String u = url(png(100, 50));
      Future<(int?, int?)> size(String attributes) async {
        final WoObject o = objectOf(await paste('<p>a<img src="$u" $attributes></p>'));
        return (o.width, o.height);
      }

      expect(await size(''), (1500, 750));
      expect(await size('width=200'), (3000, 1500));
      expect(await size('width=200 height=200'), (3000, 3000));
      expect(await size('style="height:36pt"'), (1440, 720));
      expect(await size('width="100%"'), (1500, 750));
      expect((await size('width=5000')).$1, 9026);
    });

    test('images elsewhere', () async {
      final List<String> asked = <String>[];
      Future<Uint8List?> load(String url) async {
        asked.add(url);
        return url == 'a.png' ? png(10, 10) : null;
      }

      final WoDocument d = await paste('x<img src="a.png">y<img src="b.png"><img src="a.png" width=1 height=1>', loadImage: load);
      expect(asked, <String>['a.png', 'b.png']);
      expect(d.paragraphs.first.text, 'x${woObjectCharacter}y');
      expect(await woFragmentFromHtml('<img src="a.png">'), isNull);
      expect((await woFragmentFromHtml('<img src="a.png">', loadImage: load))!.text, woObjectCharacter);
      expect(await woFragmentFromHtml('<img src="data:image/png;base64,%%%">'), isNull);
      // the character itself is no picture
      expect((await woFragmentFromHtml('a\uFFFCb<img src="a.png">', loadImage: load))!.text, 'ab$woObjectCharacter');
    });
  });
}

void _placeTests() {
  String xmlOf(WoDocument d) => utf8.decode(WoDocument.read(d.save()).package.bytesOf('word/document.xml')!);
  WoFloating? floating(WoDocument d) => objectOf(d).floating;
  const WoFloating place = WoFloating(
      x: -100, y: 300, wrap: WoWrap.square, distances: (left: 180, top: 0, right: 180, bottom: 0), zOrder: 4);

  test('from the line to floating and back', () {
    final WoDocument d = withPicture(png(96, 48), description: 'd');
    final WoHistory history = WoHistory(d);
    final String before = xmlOf(d);
    WoParagraph p() => d.paragraphs.first;
    history.apply(WoPlacePicture(p(), 1, place));
    expect((floating(WoDocument.read(d.save())), p().text), (place, 'a${woObjectCharacter}b'));
    expect(d.package.bytesOf(d.pictureAt(p(), 1)!.part), png(96, 48));
    // the order of the elements that the schema wants
    final RegExp names = RegExp('<wp:([a-zA-Z]+)');
    expect(names.allMatches(xmlOf(d)).map((RegExpMatch m) => m[1]), <String>[
      'anchor', 'simplePos', 'positionH', 'posOffset', 'positionV', 'posOffset', 'extent', 'effectExtent', //
      'wrapSquare', 'docPr', 'cNvGraphicFramePr',
    ]);
    for (final WoWrap wrap in WoWrap.values) {
      final WoFloating other = WoFloating(
          horizontalFrom: 'page', horizontalAlign: 'right', verticalFrom: 'margin', verticalAlign: 'bottom', //
          wrap: wrap, wrapSide: wrap == WoWrap.tight ? WoWrapSide.largest : WoWrapSide.both, behindText: wrap == WoWrap.none, zOrder: 9);
      history.apply(WoPlacePicture(p(), 1, other));
      expect(floating(WoDocument.read(d.save())), other);
    }
    history.apply(WoPlacePicture(p(), 1, null));
    expect(xmlOf(d), before);
    while (history.canUndo) {
      history.undo();
    }
    expect(xmlOf(d), before);
    expect(() => d.apply(WoPlacePicture(p(), 0, place)), throwsA(isA<WoDocxException>()));
  });

  test('the outline of a tight picture and attributes of others stay', () {
    final WoDocument d = withPicture(png(96, 48));
    d.apply(WoPlacePicture(d.paragraphs.first, 1, place.copyWith(wrap: WoWrap.tight)));
    final WoDocxPackage package = WoDocxPackage.read(d.save());
    package.setBytes('word/document.xml', utf8.encode(utf8.decode(package.bytesOf('word/document.xml')!)
        .replaceFirst('<wp:lineTo x="0" y="21600"/>', '<wp:lineTo x="700" y="21600"/>')
        .replaceFirst(' simplePos=', ' xmlns:q="urn:q" q:id="5" simplePos=')
        .replaceFirst('locked="0"', 'locked="1"')));
    final WoDocument e = WoDocument.read(package.save());
    e.apply(WoPlacePicture(e.paragraphs.first, 1, floating(e)!.copyWith(y: 77)));
    expect(floating(e)!.y, 77);
    expect(xmlOf(e), allOf(contains('x="700"'), contains('q:id="5"'), contains('locked="1"')));
    // the text goes around the outline; one of the whole picture is none
    const List<({int x, int y})> outline = <({int x, int y})>[(x: 0, y: 0), (x: 700, y: 21600), (x: 21600, y: 21600), (x: 21600, y: 0)];
    expect(floating(d)!.outline, isNull);
    expect(floating(e)!.outline, outline);
    // it stays with another distance, and in copies
    e.apply(WoPlacePicture(e.paragraphs.first, 1, floating(e)!.copyWith(wrap: WoWrap.through, distances: (left: 1, top: 2, right: 3, bottom: 4))));
    expect(floating(WoDocument.read(e.save()))!.outline, outline);
    final WoParagraph p = e.paragraphs.first;
    final WoFragment f = WoFragment.fromXml(e.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 3)).toXml());
    final WoDocument to = WoDocument.blank();
    to.apply(WoInsertFragment(to.paragraphs.first, 0, f));
    expect(floating(to), floating(e));
    expect(floating(e)!.copyWith(wrap: WoWrap.square).outline, isNull);
  });

  test('attached to another paragraph', () {
    final WoDocument d = withPicture(png(96, 48));
    final WoHistory history = WoHistory(d);
    history.apply(WoSplitParagraph(d.paragraphs.first, 3));
    history.apply(WoInsertText(d.paragraphs.last, 0, 'cde'));
    final String before = xmlOf(d);
    List<String> texts() => <String>[for (final WoParagraph p in d.paragraphs) p.text];
    void move(int from, int offset, int to, int at) {
      final WoChange c = history.apply(WoPlacePicture(d.paragraphs.elementAt(from), offset, place, to: (paragraph: d.paragraphs.elementAt(to), offset: at)));
      expect((c.caret.paragraph, c.caret.offset), (d.paragraphs.elementAt(to), d.paragraphs.elementAt(to).text.indexOf(woObjectCharacter) + 1));
    }

    const String o = woObjectCharacter;
    move(0, 1, 1, 0);
    expect(texts(), <String>['ab', '${o}cde']);
    move(1, 0, 1, 3);
    expect(texts(), <String>['ab', 'cd${o}e']);
    move(1, 2, 0, 1);
    expect(texts(), <String>['a${o}b', 'cde']);
    move(0, 1, 0, 3);
    expect(texts(), <String>['ab$o', 'cde']);
    expect(floating(d), place);
    for (int i = 0; i < 4; i++) {
      history.undo();
    }
    expect(xmlOf(d), before);
  });

  test('copied pictures stay floating', () {
    final WoDocument d = withPicture(png(96, 48));
    d.apply(WoPlacePicture(d.paragraphs.first, 1, place));
    final WoParagraph p = d.paragraphs.first;
    final WoFragment f = WoFragment.fromXml(d.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 3)).toXml());
    final WoDocument to = WoDocument.blank();
    to.apply(WoInsertFragment(to.paragraphs.first, 0, f));
    expect(floating(WoDocument.read(to.save())), place);
    // not in a footnote
    final WoParagraph note =
        to.apply(WoInsertNote(to.paragraphs.first, 3, WoNoteKind.footnote, text: 'n')).caret.paragraph;
    final WoChange c = to.apply(WoInsertFragment(note, 0, f));
    expect(to.objectAt(c.caret.paragraph, c.caret.paragraph.text.indexOf('a$woObjectCharacter') + 1)!.floating, isNull);
  });

  test('another size', () {
    final WoDocument d = withPicture(png(96, 48));
    final WoHistory history = WoHistory(d);
    final String before = xmlOf(d);
    history.apply(WoResizePicture(d.paragraphs.first, 1, 700, 900));
    expect((objectOf(d).width, objectOf(d).height), (700, 900));
    history.apply(WoPlacePicture(d.paragraphs.first, 1, place));
    history.apply(WoResizePicture(d.paragraphs.first, 1, 1440, 720));
    final WoDocument read = WoDocument.read(d.save());
    expect((objectOf(read).width, objectOf(read).height, floating(read)), (1440, 720, place));
    expect(() => d.apply(WoResizePicture(d.paragraphs.first, 1, 0, 9)), throwsA(isA<WoDocxException>()));
    expect(() => d.apply(WoResizePicture(d.paragraphs.first, 0, 9, 9)), throwsA(isA<WoDocxException>()));
    while (history.canUndo) {
      history.undo();
    }
    expect(xmlOf(d), before);
  });

  test('another place among the others', () {
    final WoDocument d = withPicture(png(96, 48));
    expect(() => d.apply(WoOrderObject(d.paragraphs.first, 1, 3)), throwsA(isA<WoDocxException>()));
    d.apply(WoPlacePicture(d.paragraphs.first, 1, place));
    d.apply(WoOrderObject(d.paragraphs.first, 1, 251658240));
    expect(floating(WoDocument.read(d.save())), place.copyWith(zOrder: 251658240));
  });

  test('an old shape among the others', () {
    for (final (String style, bool behind) in <(String, bool)>[(';z-index:7', false), ('', false), (';z-index:-9', true)]) {
      final WoDocxPackage package = WoDocxPackage.read(withPicture(png(96, 48)).save());
      package.setBytes('word/document.xml', utf8.encode(utf8.decode(package.bytesOf('word/document.xml')!).replaceFirst(
          RegExp('<w:drawing>.*</w:drawing>'),
          '<w:pict xmlns:v="urn:schemas-microsoft-com:vml"><v:rect style="position:absolute;width:20pt;height:20pt$style"/></w:pict>')));
      final WoDocument e = WoDocument.read(package.save());
      for (final int order in <int>[5, 12, 251659264]) {
        e.apply(WoOrderObject(e.paragraphs.first, 1, order));
        final WoFloating f = floating(WoDocument.read(e.save()))!;
        expect((f.behindText, f.zOrder), (behind, order));
        if (behind && order > 12) expect(xmlOf(e), contains('z-index:-251657216'));
      }
    }
  });

  test('aligned', () {
    final WoFloating f = place.copyWith(horizontalFrom: 'margin', horizontalAlign: 'center');
    expect((f.horizontalFrom, f.horizontalAlign, f.verticalAlign, f.y), ('margin', 'center', null, 300));
    expect(f.copyWith(x: 5).horizontalAlign, isNull);
    expect(f.copyWith(behindText: true).horizontalAlign, 'center');
  });
}

void _replaceTests() {
  final WoImageData grey = WoImageData.read(png(20, 10))!;
  final WoImageData dark = WoImageData.read(png(20, 10, grey: 10))!;

  WoTextPoint insert(WoHistory history, int offset, WoImageData image) {
    final WoParagraph p = history.document.paragraphs.first;
    final WoTextPoint after = history.apply(WoInsertFragment(p, offset, WoFragment.picture(image))).caret;
    return (paragraph: after.paragraph, offset: offset);
  }

  Uint8List shown(WoDocument d, int offset) =>
      d.package.bytesOf(d.pictureAt(d.paragraphs.first, offset)!.part)!;

  test('replacing the image of one of two equal pictures', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory history = WoHistory(d);
    history.apply(WoInsertText(d.paragraphs.first, 0, 'ab'));
    insert(history, 1, grey);
    insert(history, 3, grey);
    expect(d.pictureAt(d.paragraphs.first, 0), isNull);
    final WoPictureReference second = WoPictureReference(d, d.paragraphs.first, 3);
    // text typed before it meanwhile
    history.apply(WoInsertText(d.paragraphs.first, 0, 'xy'));
    expect(second.find()!.offset, 5);
    expect(second.replace(history.apply, dark), isNotNull);
    expect(<Uint8List>[shown(d, 3), shown(d, 5)], <Uint8List>[grey.bytes, dark.bytes]);
    history.undo();
    expect(<Uint8List>[shown(d, 3), shown(d, 5)], <Uint8List>[grey.bytes, grey.bytes]);
    expect(second.find()!.offset, 5);
    history.redo();
    final WoDocument read = WoDocument.read(d.save());
    expect(<Uint8List>[shown(read, 3), shown(read, 5)], <Uint8List>[grey.bytes, dark.bytes]);
    // deleted: the other one is not taken for it
    history.apply(WoDeleteText((paragraph: d.paragraphs.first, offset: 5), (paragraph: d.paragraphs.first, offset: 6)));
    expect(second.find(), isNull);
    expect(second.replace(history.apply, grey), isNull);
  });

  test('an image with fewer pixels makes the picture smaller', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory history = WoHistory(d);
    insert(history, 0, grey);
    final WoObject before = objectOf(d);
    history.apply(WoReplacePicture(d.paragraphs.first, 0, WoImageData.read(png(10, 10))!));
    expect((objectOf(d).width, objectOf(d).height), (before.width! ~/ 2, before.height));
    final String xml = utf8.decode(WoDocument.read(d.save()).package.bytesOf('word/document.xml')!);
    final List<String?> widths = <String?>[
      for (final RegExpMatch m in RegExp('<(?:wp:extent|a:ext) cx="([0-9]+)"').allMatches(xml)) m.group(1),
    ];
    expect((widths.length, widths.toSet().length), (2, 1));
    history.undo();
    expect((objectOf(d).width, objectOf(d).height), (before.width, before.height));
  });

  test('a picture cut and pasted is found', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory history = WoHistory(d);
    history.apply(WoInsertText(d.paragraphs.first, 0, 'ab'));
    final WoTextPoint at = insert(history, 0, grey);
    final WoPictureReference reference = WoPictureReference(d, at.paragraph, 0);
    final WoFragment cut = d.copyFragment(at, (paragraph: at.paragraph, offset: 1));
    history.apply(WoDeleteText(at, (paragraph: at.paragraph, offset: 1)));
    expect(reference.find(), isNull);
    history.apply(WoInsertFragment(d.paragraphs.first, 2, cut));
    expect(reference.find()!.offset, 2);
  });

  test('one of two equal pictures is found after it was moved', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory history = WoHistory(d);
    history.apply(WoInsertText(d.paragraphs.first, 0, 'ab'));
    insert(history, 0, grey);
    insert(history, 3, grey);
    WoTextPoint at(int offset) => (paragraph: d.paragraphs.first, offset: offset);
    final WoPictureReference first = WoPictureReference(d, d.paragraphs.first, 0);
    final WoPictureReference second = WoPictureReference(d, d.paragraphs.first, 3);
    // a copy is another picture
    final WoFragment copy = d.copyFragment(at(0), at(1));
    history.apply(WoInsertFragment(d.paragraphs.first, 4, copy));
    expect((first.find()!.offset, second.find()!.offset), (0, 3));
    history.undo();
    // moved: P a b Q -> a P b Q
    history.transact('Move', () {
      history.apply(WoDeleteText(at(0), at(1)));
      return (anchor: at(1), caret: history.apply(WoInsertFragment(d.paragraphs.first, 1, copy)).caret);
    });
    expect((first.find()?.offset, second.find()?.offset), (1, 3));
    expect(first.replace(history.apply, dark), isNotNull);
    expect(<Uint8List>[shown(d, 1), shown(d, 3)], <Uint8List>[dark.bytes, grey.bytes]);
    // moved after it was replaced, through the clipboard of the system
    final WoFragment cut = WoFragment.fromXml(d.copyFragment(at(1), at(2)).toXml());
    history.apply(WoDeleteText(at(1), at(2)));
    expect(first.find(), isNull);
    history.apply(WoInsertFragment(d.paragraphs.first, 2, cut));
    expect((first.find()?.offset, second.find()?.offset), (2, 3));
    // pasted once more: the first one stays the picture
    history.apply(WoInsertFragment(d.paragraphs.first, 0, cut));
    expect((first.find()?.offset, second.find()?.offset), (3, 4));
    for (int i = 0; i < 5; i++) {
      history.undo();
    }
    expect((first.find()?.offset, second.find()?.offset), (0, 3));
  });

  test('the size and the turn stay, other forms of the image go', () {
    final WoDocument d = withPicture(jpeg(400, 300, orientation: 6));
    final WoImageData dark = WoImageData.read(png(400, 300, grey: 10))!;
    final WoObject before = objectOf(d);
    final XmlElement blip = d.package.xmlOf('word/document.xml').descendantElements
        .firstWhere((XmlElement e) => e.name.local == 'blip');
    blip.children.add(XmlDocument.parse('<a:extLst xmlns:a="${blip.name.namespaceUri}"/>').rootElement.copy());
    final WoParagraph p = d.paragraphs.single;
    d.apply(WoReplacePicture(p, p.text.indexOf(woObjectCharacter), dark));
    final WoObject after = objectOf(d);
    expect((after.width, after.height, after.picture!.rotation), (before.width, before.height, 90));
    expect(d.package.bytesOf(after.picture!.part), dark.bytes);
    expect(utf8.decode(WoDocument.read(d.save()).package.bytesOf('word/document.xml')!), isNot(contains('extLst')));
    expect(() => d.apply(WoReplacePicture(d.paragraphs.single, 0, dark)), throwsA(isA<WoDocxException>()));
  });
}
