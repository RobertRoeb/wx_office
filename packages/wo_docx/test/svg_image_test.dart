// SVG drawings: reading them, what all ports draw alike, and finding them in
// a document.
import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _svg = 'http://www.w3.org/2000/svg';
const String _ns = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"';

WoSvgImage? _read(String svg) => WoSvgImage.read(utf8.encode(svg));
WoSvgImage _box(String content) => _read('<svg $_ns viewBox="0 0 20 10">$content</svg>')!;

void main() {
  test('the size', () {
    (double, double)? size(String attributes) {
      final WoSvgImage? svg = _read('<svg $_ns $attributes><path d="M0 0h9"/></svg>');
      return svg == null ? null : (svg.width, svg.height);
    }

    expect(size('viewBox="0 0 20 10"'), (20, 10));
    expect(size('viewBox="0,0, 20,10" width="100%" height="100%"'), (20, 10));
    expect(size('viewBox="0 0 20 10" width="1in"'), (96, 48));
    expect(size('width="72pt" height="25.4mm"'), (96, 96));
    expect(size('width="50"'), isNull);
    expect(size('viewBox="0 0 0 10"'), isNull);
    expect(size(''), isNull);
    final String markup = _read('<svg $_ns width="30" height="20"/>')!.markup(300, 100);
    for (final String s in <String>['viewBox="0 0 30', 'width="300"', 'height="100"', 'preserveAspectRatio="none"']) {
      expect(markup, contains(s));
    }
    expect(' width='.allMatches(markup).length, 1);
  });

  test('what is no drawing', () {
    for (final String s in <String>['', 'text', '<svg', '<html/>', '<svg xmlns="urn:x" viewBox="0 0 1 1"/>']) {
      expect(_read(s), isNull, reason: s);
    }
    expect(WoSvgImage.read(Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 0, 1, 2])), isNull);
  });

  test('other encodings and entities', () {
    const String svg = '<svg viewBox="0 0 2 1"><title>é</title><g/></svg>';
    expect(_read('\uFEFF$svg')!.markup(2, 1), contains('xmlns="http://www.w3.org/2000/svg"'));
    final ByteData utf16 = ByteData(2 + 2 * svg.length)..setUint16(0, 0xFFFE);
    for (int i = 0; i < svg.length; i++) {
      utf16.setUint16(2 + 2 * i, svg.codeUnitAt(i), Endian.little);
    }
    expect(WoSvgImage.read(utf16.buffer.asUint8List())!.width, 2);
    final WoSvgImage illustrator = _read('<!DOCTYPE svg PUBLIC "a" "b" [<!ENTITY ns_svg "http://www.w3.org/2000/svg">]>'
        '<svg xmlns="&ns_svg;" viewBox="0 0 2 1"><g/></svg>')!;
    expect((illustrator.isPortable, illustrator.markup(2, 1).contains('ENTITY')), (true, false));
  });

  test('style sheets become attributes', () {
    final WoSvgImage svg = _box('<style>/* Word */ .a_Fill{fill:#4472C4;} #x{fill:red} path{fill:blue;stroke:url(#g)} '
        'path.b, .c {stroke-width:2}</style>'
        '<path class="a_Fill" d="M0 0"/><path id="x" class="a_Fill b"/><path class="a_Fill" style="fill:green"/><rect class="c"/>');
    expect(svg.isPortable, isTrue);
    final String s = svg.markup(20, 10);
    expect(s, isNot(contains('<style')));
    expect(<String>[for (final RegExpMatch m in RegExp('style="(.*?)"').allMatches(s)) m[1]!], <String>[
      'fill:#4472C4;stroke:url(#g)',
      'fill:red;stroke:url(#g);stroke-width:2',
      'fill:green;stroke:url(#g)',
      'stroke-width:2',
    ]);
    for (final String css in <String>['g path{fill:red}', '@media print{a{fill:red}}', 'a:hover{fill:red}', 'a{fill:red !important}']) {
      final WoSvgImage other = _box('<style>$css</style><path/>');
      expect((other.isPortable, other.markup(2, 1).contains('<style')), (false, true), reason: css);
    }
  });

  test('what all ports draw alike', () {
    for (final String s in <String>[
      '<defs><linearGradient id="g"><stop offset="0"/></linearGradient><clipPath id="c"><rect/></clipPath></defs>'
          '<g clip-path="url(#c)" fill="url(#g)" filter="none"><use xlink:href="#a"/></g>',
      '<image href="data:image/png;base64,AAAA"/>',
      '<title>t</title><metadata><rdf xmlns="urn:r"/></metadata><x xmlns="urn:x"/>',
    ]) {
      expect(_box(s).isPortable, isTrue, reason: s);
    }
    for (final String s in <String>[
      '<text>a</text>',
      '<path filter="url(#f)"/>',
      '<path style="marker-end:url(#m)"/>',
      '<path fill="var(--x)"/>',
      '<path fill="url(other.svg#g)"/>',
      '<g><foreignObject/></g>',
      '<svg/>',
      '<image href="http://example.com/a.png"/>',
      '<path><animate/></path>',
    ]) {
      expect(_box(s).isPortable, isFalse, reason: s);
    }
    final String s = _box('<script>x</script><g onload="x()"><image href="http://example.com/a.png"/></g>').markup(2, 1);
    expect(s, isNot(anyOf(contains('script'), contains('onload'), contains('example'))));
  });

  test('in a document', () {
    final WoDocument d = WoDocument.blank();
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.fromPixels(1, 1, Uint8List(4)))));
    final WoDocxPackage p = d.package;
    p.addPart('word/media/image2.svg', utf8.encode('<svg $_ns viewBox="0 0 2 1"/>'), contentType: 'image/svg+xml');
    final String id = p.addRelationship(d.mainPart, woRelImage, 'word/media/image2.svg');
    final String xml = p.xmlOf(d.mainPart).toXmlString();
    WoPicture picture(String xml) {
      p.setBytes(d.mainPart, utf8.encode(xml));
      final WoDocument read = WoDocument.read(WoDocument.fromPackage(p).save());
      return read.pictureAt(read.paragraphs.first, 0)!;
    }

    final RegExp blip = RegExp(r'<a:blip ([^>]*?)/>');
    final WoPicture both = picture(xml.replaceFirstMapped(
        blip,
        (Match m) => '<a:blip ${m[1]}><a:extLst><a:ext uri="{96DAC541-7B7A-43D3-8B79-37D633B846F1}"><asvg:svgBlip '
            'xmlns:asvg="http://schemas.microsoft.com/office/drawing/2016/SVG/main" r:embed="$id"/></a:ext></a:extLst></a:blip>'));
    expect((both.part, both.svgPart), ('word/media/image1.png', 'word/media/image2.svg'));
    final WoPicture alone = picture(xml.replaceFirstMapped(blip, (_) => '<a:blip r:embed="$id"/>'));
    expect((alone.part, alone.svgPart), ('word/media/image2.svg', 'word/media/image2.svg'));
  });

  group('inserted', () {
    final Uint8List file = utf8.encode('<svg $_ns viewBox="0 0 96 48"><path d="M0 0h9"/></svg>');
    WoImageData image() => WoImageData.fromPixels(16, 8, Uint8List(512)).withSvg(WoSvgImage.read(file)!);
    WoPicture first(WoDocument d) => d.pictureAt(d.paragraphs.first, 0)!;

    test('both files are written', () {
      final WoHistory history = WoHistory(WoDocument.blank());
      final WoDocument d = history.document;
      history.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(image())));
      history.apply(WoInsertFragment(d.paragraphs.first, 1, WoFragment.picture(image())));
      final WoDocument saved = WoDocument.read(d.save());
      final WoPicture picture = first(saved);
      expect((picture.part, picture.svgPart), ('word/media/image1.png', 'word/media/image2.svg'));
      expect(saved.package.bytesOf(picture.svgPart!), file);
      expect(saved.package.contentTypeOf(picture.svgPart!), 'image/svg+xml');
      expect(saved.package.partNames.where((String n) => n.startsWith('word/media/')).length, 2);
      final WoObject o = saved.objectAt(saved.paragraphs.first, 0)!;
      expect((o.width, o.height), (1440, 720)); // 96 x 48 pixels, not 16 x 8
      expect(saved.package.xmlOf(saved.mainPart).toXmlString(), contains('{96DAC541-7B7A-43D3-8B79-37D633B846F1}'));
      history
        ..undo()
        ..undo();
      final WoDocument without = WoDocument.read(d.save());
      expect(without.package.partNames.where((String n) => n.startsWith('word/media/')), isEmpty);
    });

    test('replaced: both files, the size as the drawings say', () {
      final Uint8List larger = utf8.encode('<svg $_ns viewBox="0 0 192 48"><path d="M0 0h99"/></svg>');
      final WoImageData other = WoImageData.fromPixels(12, 3, Uint8List(144)).withSvg(WoSvgImage.read(larger)!);
      final WoHistory history = WoHistory(WoDocument.blank());
      final WoDocument d = history.document;
      history.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(image())));
      final WoPictureReference reference = WoPictureReference(d, d.paragraphs.first, 0);
      void check(WoDocument d, Uint8List svg, (int, int) size) {
        final WoObject o = d.objectAt(d.paragraphs.first, 0)!;
        expect(d.package.bytesOf(o.picture!.svgPart!), svg);
        expect((o.width, o.height), size);
      }

      reference.replace(history.apply, other);
      check(WoDocument.read(d.save()), larger, (2880, 720));
      expect(d.package.bytesOf(first(d).part), other.bytes);
      history.undo();
      check(d, file, (1440, 720));
      history.redo();
      check(d, larger, (2880, 720));
      // an image in its place: no drawing any more
      reference.replace(history.apply, WoImageData.fromPixels(12, 3, Uint8List(144)));
      expect(first(d).svgPart, isNull);
      // a drawing that has no image beside it
      for (final bool isNamed in <bool>[true, false]) {
        history.undo();
        final XmlElement blip = d.package
            .xmlOf(d.mainPart)
            .descendantElements
            .firstWhere((XmlElement e) => e.name.local == 'blip');
        final XmlAttribute embed = blip.attributes.firstWhere((XmlAttribute a) => a.name.local == 'embed');
        if (!isNamed) {
          blip.attributes.remove(embed);
        } else {
          final XmlElement svg = blip.descendantElements.firstWhere((XmlElement e) => e.name.local == 'svgBlip');
          embed.value = svg.attributes.firstWhere((XmlAttribute a) => a.name.local == 'embed').value;
        }
        expect(first(d).part, first(d).svgPart);
        history.apply(WoReplacePicture(d.paragraphs.first, 0, image()));
        final WoDocument saved = WoDocument.read(d.save());
        check(saved, file, (1440, 720));
        expect(first(saved).part, endsWith('.png'));
      }
    });

    test('copying keeps the drawing, also alone', () {
      WoDocument copyOf(WoDocument d) {
        final WoParagraph p = d.paragraphs.first;
        final WoFragment copied = d.copyFragment((paragraph: p, offset: 0), (paragraph: p, offset: 1));
        final WoDocument to = WoDocument.blank();
        to.apply(WoInsertFragment(to.paragraphs.first, 0, WoFragment.fromXml(copied.toXml())));
        return WoDocument.read(to.save());
      }

      final WoDocument d = WoDocument.blank();
      d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(image())));
      final WoDocument both = copyOf(d);
      expect(both.package.bytesOf(first(both).svgPart!), file);
      expect(first(both).part, endsWith('.png'));

      final WoDocxPackage p = d.package;
      final String xml = p.xmlOf(d.mainPart).toXmlString();
      final String id = RegExp('svgBlip [^>]*r:embed="(.*?)"').firstMatch(xml)![1]!;
      p.setBytes(d.mainPart, utf8.encode(xml.replaceFirst(RegExp(r'<a:blip .*?</a:blip>'), '<a:blip r:embed="$id" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/>')));
      final WoDocument alone = copyOf(WoDocument.read(p.save()));
      expect(first(alone).part, endsWith('.svg'));
      expect(alone.package.bytesOf(first(alone).part), file);
    });

    test('missing namespaces are declared', () {
      final WoSvgImage svg = WoSvgImage.read(
          utf8.encode('<?xml version="1.0"?><svg viewBox="0 0 2 1"><use xlink:href="#a"/></svg>'))!;
      expect(utf8.decode(svg.file), startsWith('<svg xmlns="$_svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox'));
      expect(WoSvgImage.read(svg.file)!.file, svg.file);
      expect(WoSvgImage.read(file)!.file, same(file));
    });
  });

  test('the size of the whole image', () {
    final WoDocument d = WoDocument.blank();
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.fromPixels(1, 1, Uint8List(4)))));
    expect(d.pictureAt(d.paragraphs.first, 0)!.wholeSize(30, 20), (width: 30, height: 20));
  });
}
