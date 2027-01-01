// Shapes, text boxes and groups, from DrawingML and VML.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _names = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape" '
    'xmlns:wpg="http://schemas.microsoft.com/office/word/2010/wordprocessingGroup" '
    'xmlns:v="urn:schemas-microsoft-com:vml"';

WoObject _object(String xml) {
  final Archive archive = Archive();
  void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
  add('word/document.xml', '<w:document $_names><w:body><w:p><w:r>$xml</w:r></w:p></w:body></w:document>');
  final Uint8List bytes = ZipEncoder().encodeBytes(archive);
  return WoDocument.read(bytes).paragraphs.first.runs.first.objects.single;
}

// A drawing in the line of [w] x [h] twips.
String _drawing(String content, {int w = 2000, int h = 1000}) =>
    '<w:drawing><wp:inline><wp:extent cx="${w * 635}" cy="${h * 635}"/><a:graphic><a:graphicData>$content'
    '</a:graphicData></a:graphic></wp:inline></w:drawing>';

String _text(String text) => '<w:txbxContent><w:p><w:r><w:t>$text</w:t></w:r></w:p></w:txbxContent>';

String _wsp(String properties, {String after = '', String xfrm = ''}) =>
    '<wps:wsp><wps:spPr>$xfrm$properties</wps:spPr>$after</wps:wsp>';

const String _rect = '<a:prstGeom prst="rect"/>';
const String _red = '<a:solidFill><a:srgbClr val="FF0000"/></a:solidFill>';

List<WoShapePart> _parts(String properties, {int w = 2000, int h = 1000, String xfrm = '', String after = ''}) =>
    _object(_drawing(_wsp(properties, xfrm: xfrm, after: after), w: w, h: h)).shape!.parts;

void main() {
  test('a rectangle with fill and line', () {
    final WoShapePart part = _parts('$_rect$_red<a:ln w="12700"><a:solidFill><a:srgbClr val="0000FF"/></a:solidFill></a:ln>').single;
    expect((part.centerX, part.centerY, part.width, part.height, part.rotation), (1000, 500, 2000, 1000, 0));
    expect(part.svg, contains('<path d="M0 0L2000 0L2000 1000L0 1000Z" fill="#FF0000" stroke="#0000FF" stroke-width="20"'));
  });

  test('without fill and line nothing is drawn; what is no shape has none', () {
    expect(_parts('$_rect<a:noFill/><a:ln><a:noFill/></a:ln>'), isEmpty);
    expect(_object(_drawing('<c:chart xmlns:c="urn:c"/>')).shape, isNull);
  });

  test('every preset has finite numbers, also without width or height', () {
    const List<String> names = <String>[
      'roundRect', 'ellipse', 'star5', 'noSmoking', 'blockArc', 'pie', 'arc', 'cloudCallout', 'moon', 'sun', 'can', 'wave', //
      'uturnArrow', 'quadArrow', 'leftBrace', 'mathMultiply', 'wedgeEllipseCallout', 'bentConnector3', 'line', 'cube', 'gear6',
    ];
    for (final String name in names) {
      for (final (int w, int h) in <(int, int)>[(2000, 1000), (0, 1000), (1000, 0)]) {
        for (final WoShapePart p in _parts('<a:prstGeom prst="$name"/>$_red<a:ln>$_red</a:ln>', w: w, h: h)) {
          expect(p.svg, isNot(matches('NaN|Infinity')), reason: '$name $w x $h');
        }
      }
    }
  });

  test('colours are changed as in Word', () {
    String? colour(String change) => RegExp('fill="#(.{6})"')
        .firstMatch(_parts('$_rect<a:solidFill><a:srgbClr val="156082">$change</a:srgbClr></a:solidFill>').single.svg!)
        ?.group(1);
    expect(colour(''), '156082');
    // (the line of the usual style in the theme of Word, as in its PDF)
    expect(colour('<a:shade val="15000"/>'), '042433');
    expect(colour('<a:lumMod val="0"/>'), '000000');
    expect(colour('<a:lumMod val="0"/><a:lumOff val="100000"/>'), 'FFFFFF');
    expect(_parts('$_rect<a:solidFill><a:srgbClr val="156082"><a:alpha val="50000"/></a:srgbClr></a:solidFill>').single.svg,
        contains('fill-opacity="0.5"'));
  });

  test('an outline of its own, with formulas', () {
    final String svg = _parts('<a:custGeom><a:gdLst><a:gd name="m" fmla="*/ w 1 2"/></a:gdLst><a:rect l="m" t="0" r="r" b="b"/>'
            '<a:pathLst><a:path><a:moveTo><a:pt x="m" y="0"/></a:moveTo><a:lnTo><a:pt x="r" y="b"/></a:lnTo><a:close/></a:path>'
            '<a:path w="10" h="10" fill="none"><a:moveTo><a:pt x="5" y="5"/></a:moveTo><a:lnTo><a:pt x="10" y="5"/></a:lnTo></a:path>'
            '</a:pathLst></a:custGeom>$_red<a:ln>$_red</a:ln>')
        .single
        .svg!;
    expect(svg, contains('d="M1000 0L2000 1000Z"'));
    expect(svg, contains('d="M1000 500L2000 500" fill="none"'));
  });

  test('text: box, margins, direction; mirrored shapes do not mirror it', () {
    WoShapePart text(String body, {String xfrm = ''}) =>
        _parts('$_rect$_red', xfrm: xfrm, after: '<wps:txbx>${_text('Hello')}</wps:txbx><wps:bodyPr $body/>').last;
    final WoShapePart plain = text('anchor="ctr"');
    expect((plain.width, plain.height, plain.centerX, plain.centerY), (2000 - 288, 1000 - 144, 1000, 500));
    expect((plain.text!.anchor, plain.text!.paragraphs.single.text), ('ctr', 'Hello'));
    final WoShapePart down = text('vert="vert"');
    expect((down.width, down.height, down.rotation), (1000 - 144, 2000 - 288, 90));
    final WoShapePart mirrored = text('lIns="635000"', xfrm: '<a:xfrm flipH="1"/>');
    expect(mirrored.flipHorizontal, isFalse);
    // the wide margin is on the other side
    expect(mirrored.centerX, lessThan(1000));
    expect(text('', xfrm: '<a:xfrm flipV="1"/>').rotation, 180);
  });

  test('a shape on its side needs a box that stands', () {
    final WoObject o = _object(_drawing(_wsp('$_rect$_red', xfrm: '<a:xfrm rot="5400000"/>')));
    expect((o.width, o.height), (1000, 2000));
    final WoShapePart p = o.shape!.parts.single;
    expect((p.width, p.height, p.centerX, p.centerY, p.rotation), (2000, 1000, 500, 1000, 90));
  });

  test('groups: places in their own units, turned and mirrored together', () {
    String group(String xfrm) => '<wpg:wgp><wpg:grpSpPr><a:xfrm $xfrm><a:off x="0" y="0"/><a:ext cx="1" cy="1"/>'
        '<a:chOff x="100" y="0"/><a:chExt cx="200" cy="100"/></a:xfrm></wpg:grpSpPr>'
        '${_wsp('$_rect$_red', xfrm: '<a:xfrm rot="600000"><a:off x="100" y="0"/><a:ext cx="50" cy="50"/></a:xfrm>')}</wpg:wgp>';
    final WoShapePart p = _object(_drawing(group(''))).shape!.parts.single;
    expect((p.centerX, p.centerY, p.width, p.height, p.rotation), (250, 250, 500, 500, 10));
    final WoShapePart m = _object(_drawing(group('flipH="1"'))).shape!.parts.single;
    expect((m.centerX, m.centerY, m.rotation, m.flipHorizontal), (1750, 250, 350, true));
    final WoShapePart t = _object(_drawing(group('rot="10800000"'))).shape!.parts.single;
    expect(t.centerX, closeTo(1750, 0.01));
    expect(t.centerY, closeTo(750, 0.01));
  });

  test('a shape on its side in a stretched group is stretched as it is seen', () {
    final WoShapePart p = _object(_drawing('<wpg:wgp><wpg:grpSpPr><a:xfrm><a:chOff x="0" y="0"/><a:chExt cx="100" cy="100"/></a:xfrm>'
            '</wpg:grpSpPr>${_wsp('$_rect$_red', xfrm: '<a:xfrm rot="5400000"><a:off x="0" y="0"/><a:ext cx="60" cy="30"/></a:xfrm>')}'
            '</wpg:wgp>'))
        .shape!
        .parts
        .single;
    expect((p.centerX, p.centerY, p.width, p.height), (600, 150, 600, 600));
  });

  test('arrow heads at the ends of lines', () {
    final String svg = _parts('<a:prstGeom prst="line"/><a:ln w="25400">$_red<a:tailEnd type="triangle"/></a:ln>', h: 0).single.svg!;
    // the head is three widths of 40 twips long, the line ends in it
    expect(svg, contains('M2000 0L1880 60L1880 -60Z'));
    expect(svg, contains('M0 0L1892 0'));
  });

  test('VML: shapes, text boxes and groups', () {
    final WoObject box = _object('<w:pict><v:shape type="#_x0000_t202" style="width:100pt;height:50pt" fillcolor="#ff0 [1]" '
        'strokecolor="red" strokeweight="2pt"><v:textbox inset="0,0,0,0">${_text('Old')}</v:textbox></v:shape></w:pict>');
    expect(box.shape!.parts.first.svg, contains('fill="#FFFF00" stroke="#FF0000" stroke-width="40"'));
    final WoShapePart text = box.shape!.parts.last;
    expect((text.width, text.height, text.text!.paragraphs.single.text), (2000, 1000, 'Old'));
    final WoShapePart turned = _object('<w:pict><v:rect style="width:100pt;height:50pt;rotation:20">'
            '<v:textbox>${_text('Level')}</v:textbox></v:rect></w:pict>')
        .shape!
        .parts
        .last;
    expect((turned.text != null, turned.rotation), (true, 0));
    final WoObject group = _object('<w:pict><v:group style="width:100pt;height:50pt" coordsize="200,100">'
        '<v:oval style="position:absolute;left:100;top:0;width:100;height:100" stroked="f"/></v:group></w:pict>');
    final WoShapePart oval = group.shape!.parts.single;
    expect((oval.centerX, oval.centerY, oval.width), (1500, 500, 1000));
    expect(oval.svg, isNot(contains('stroke-width')));
    // an outline that cannot be read stays a placeholder
    expect(_object('<w:pict><v:shape style="width:72pt;height:36pt" path="m0,0l1,1e"/></w:pict>').shape, isNull);
  });
}
