// Reading and writing SVG, how elements look, what lies at a point.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_drawing/wo_drawing.dart';

const String _ns = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"';

WoDrawing _box(String content) => WoDrawing.parse('<svg $_ns viewBox="0 0 200 100">$content</svg>')!;

Matcher _near(double left, double top, double width, double height, [double by = 1e-6]) => isA<WoDrawingRect>()
    .having((WoDrawingRect r) => r.left, 'left', closeTo(left, by))
    .having((WoDrawingRect r) => r.top, 'top', closeTo(top, by))
    .having((WoDrawingRect r) => r.width, 'width', closeTo(width, by))
    .having((WoDrawingRect r) => r.height, 'height', closeTo(height, by));

void main() {
  group('file', () {
    test('what is not known stays', () {
      const String svg = '<?xml version="1.0" encoding="UTF-8"?>\n<!-- made by hand -->\n'
          '<svg $_ns xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" viewBox="0 0 9 9" inkscape:version="1.4">\n'
          '  <metadata><inkscape:grid id="a" x="1"/></metadata>\n'
          '  <style><![CDATA[ .a > b { fill: red } ]]></style>\n'
          '  <foo bar="&lt;1 &amp; &quot;2&quot;"/> a &lt; b\n'
          '  <g inkscape:label="Layer 1"><!-- x --><path d="M0,0 h1"/></g>\n</svg>\n';
      expect(WoDrawing.parse(svg)!.write(), svg);
    });

    test('what browsers refuse before the drawing', () {
      expect(WoDrawing.parse('<!-- a --><?xml version="1.0" encoding="latin1"?>x<svg $_ns/>')!.write(),
          '<?xml version="1.0" encoding="UTF-8"?><!-- a --><svg $_ns/>');
    });

    test('what is no drawing', () {
      for (final String s in <String>['', 'text', '<svg', '<html/>', '<svg xmlns="urn:x"/>', '${'<g>' * 9}${'</g>' * 9}']) {
        expect(WoDrawing.parse(s), isNull, reason: s);
      }
      expect(WoDrawing.parse('<svg>${'<g>' * 300}${'</g>' * 300}</svg>'), isNull);
      expect(WoDrawing.read(Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 0, 1, 2])), isNull);
    });

    test('encodings, entities, prefixes and missing namespaces', () {
      const String svg = '<svg viewBox="0 0 2 1"><title>é</title><use xlink:href="#a"/></svg>';
      final String declared = WoDrawing.read(utf8.encode('\uFEFF$svg'))!.write();
      expect(declared, contains('xmlns="http://www.w3.org/2000/svg"'));
      expect(declared, contains('xmlns:xlink='));
      final ByteData utf16 = ByteData(2 + 2 * svg.length)..setUint16(0, 0xFFFE);
      for (int i = 0; i < svg.length; i++) {
        utf16.setUint16(2 + 2 * i, svg.codeUnitAt(i), Endian.little);
      }
      expect(WoDrawing.read(utf16.buffer.asUint8List())!.write(), declared);

      final WoDrawing illustrator = WoDrawing.parse('<!DOCTYPE svg PUBLIC "a" "b" [<!ENTITY ns_svg "http://www.w3.org/2000/svg">]>'
          '<svg xmlns="&ns_svg;" viewBox="0 0 2 1"><rect width="1" height="1"/></svg>')!;
      expect(illustrator.write(), startsWith('<svg xmlns="http://www.w3.org/2000/svg"'));
      expect(illustrator.items, hasLength(1));

      final WoDrawing prefixed =
          WoDrawing.parse('<s:svg xmlns:s="http://www.w3.org/2000/svg"><s:rect width="1" height="1"/></s:svg>')!;
      expect(prefixed.root.elements.single.kind, WoDrawingKind.shape);
      WoDrawingHistory(prefixed).apply(WoInsertElements(<WoDrawingElement>[WoDrawingElement.line(0, 0, 1, 1)]));
      expect(prefixed.write(), contains('<s:line '));
    });

    test('size', () {
      (double, double, WoDrawingRect) size(String attributes) {
        final WoDrawing d = WoDrawing.parse('<svg $_ns $attributes/>')!;
        return (d.width, d.height, d.viewBox);
      }

      expect(size('viewBox="1 2 20 10"'), (20, 10, const WoDrawingRect(1, 2, 20, 10)));
      expect(size('viewBox="0,0,20,10" width="1in"'), (96, 48, const WoDrawingRect(0, 0, 20, 10)));
      expect(size('viewBox="0 0 20 10" width="100%" height="100%"'), (20, 10, const WoDrawingRect(0, 0, 20, 10)));
      expect(size('width="72pt" height="25.4mm"'), (96, 96, const WoDrawingRect(0, 0, 96, 96)));
      expect(size(''), (300, 150, const WoDrawingRect(0, 0, 300, 150)));
      final WoDrawing own = WoDrawing(400, 300);
      expect((own.width, own.height), (400, 300));
      expect(own.items, isEmpty);
    });
  });

  group('path', () {
    String read(String d) => WoDrawingPath.parse(d).toSvg();

    test('commands', () {
      expect(read('M1 2 3 4l1 1h2v-3H0V0z'), 'M1 2L3 4L4 5L6 5L6 2L0 2L0 0Z');
      expect(read('m1,2 3,4zl1 1'), 'M1 2L4 6ZM1 2L2 3');
      expect(read('M0 0C1 1 2 2 3 0S5 1 6 0'), 'M0 0C1 1 2 2 3 0C4 -2 5 1 6 0');
      expect(read('M0 0Q3 3 6 0T12 0'), 'M0 0C2 2 4 2 6 0C8 -2 10 -2 12 0');
      expect(read('M.5.5-1-1e1'), 'M0.5 0.5L-1 -10');
      // up to the first error
      expect(read('M0 0L1 1L2 x L3 3'), 'M0 0L1 1');
      expect(read('L1 1'), '');
      expect(read('M0 0Z 5 5'), 'M0 0Z');
    });

    test('arcs', () {
      // flags without spaces, a half circle to the right of the line
      final WoDrawingPath half = WoDrawingPath.parse('M0 0a10 10 0 0120 0');
      expect(half.segments.last.to, const WoDrawingPoint(20, 0));
      expect(half.bounds, _near(0, -10, 20, 10, 0.01));
      expect(WoDrawingPath.parse('M0 0A10 10 0 0 0 20 0').bounds, _near(0, 0, 20, 10, 0.01));
      // the long way round; too small a radius grows
      expect(WoDrawingPath.parse('M0 0A10 10 0 1 1 10 10').bounds, _near(0, -10, 20, 20, 0.01));
      expect(WoDrawingPath.parse('M0 0A1 1 0 0 1 20 0').bounds, _near(0, -10, 20, 10, 0.01));
      expect(read('M0 0A0 5 0 0 1 9 9'), 'M0 0L9 9');
      // a turned ellipse
      expect(WoDrawingPath.parse('M0 -20A10 20 90 0 1 0 20').bounds!.right, closeTo(40, 0.05));
    });

    test('bounds, inside and distance', () {
      // the curve reaches 3/4 of the height of its control points
      final WoDrawingPath curve = WoDrawingPath.parse('M0 0C0 40 100 40 100 0');
      expect(curve.bounds, _near(0, 0, 100, 30));
      expect((curve.contains(50, 29), curve.contains(50, 31), curve.contains(5, 25)), (true, false, false));
      expect(curve.distanceTo(50, 35), closeTo(5, 0.1));
      final WoDrawingPath rings = WoDrawingPath(<WoDrawingSegment>[
        ...WoDrawingPath.ellipse(50, 50, 40, 40).segments,
        ...WoDrawingPath.ellipse(50, 50, 20, 20).segments,
      ]);
      expect((rings.contains(50, 50), rings.contains(50, 50, evenOdd: true)), (true, false));
      expect(rings.contains(50, 15, evenOdd: true), isTrue);
    });
  });

  test('matrix', () {
    final WoDrawingMatrix m = WoDrawingMatrix.parse('translate(10 20) rotate(90), scale(2,3)');
    expect(m.apply(1, 1), const WoDrawingPoint(7, 22));
    expect(m.times(m.inverse!).isIdentity, isTrue);
    expect(WoDrawingMatrix.parse(m.toSvg()), m);
    expect(WoDrawingMatrix.parse('rotate(90 5 5)').apply(5, 0), const WoDrawingPoint(10, 5));
    expect(WoDrawingMatrix.parse('skewX(45)').apply(0, 2).x, closeTo(2, 1e-9));
    expect(WoDrawingMatrix.parse('scale(2) nonsense(3)'), WoDrawingMatrix.identity);
    expect(const WoDrawingMatrix.scaling(0, 1).inverse, isNull);
  });

  test('colours', () {
    expect(woParseCssColour('#3d7dca'), const WoColour(61, 125, 202));
    expect(woParseCssColour(' #F0A '), const WoColour(255, 0, 170));
    expect(woParseCssColour('#ff000080'), const WoColour(255, 0, 0, alpha: 128));
    expect(woParseCssColour('rgb(100%, 0%, 50%)'), const WoColour(255, 0, 128));
    expect(woParseCssColour('rgba(1,2,3,.5)'), const WoColour(1, 2, 3, alpha: 128));
    expect(woParseCssColour('hsl(120, 100%, 25%)'), const WoColour(0, 128, 0));
    expect(woParseCssColour('CornflowerBlue'), const WoColour(100, 149, 237));
    for (final String s in <String>['', '#12', '#12345', 'rgb(1,2)', 'nothing', 'url(#a)']) {
      expect(woParseCssColour(s), isNull, reason: s);
    }
  });

  group('style', () {
    test('attributes, style sheets, style and inheritance', () {
      final WoDrawing d = _box('<style>/* x */ .a{fill:#00f;stroke-width:3} #r{fill:lime} g .no{fill:red} @media print{.a{fill:red}}</style>'
          '<g fill="red" stroke="black" opacity=".5" font-size="10">'
          '<rect id="p" /><rect class="a" fill="green"/><rect id="r" class="a"/>'
          '<rect id="s" class="a" style="fill : yellow ; stroke:none; stroke-dasharray:2em,1"/></g>');
      final List<WoDrawingStyle> s = <WoDrawingStyle>[
        for (final WoDrawingElement e in d.root.elements.last.elements) d.styleOf(e),
      ];
      expect(<WoDrawingPaint>[for (final WoDrawingStyle x in s) x.fill], const <WoDrawingPaint>[
        WoColourPaint(WoColour(255, 0, 0)), WoColourPaint(WoColour(0, 0, 255)), //
        WoColourPaint(WoColour(0, 255, 0)), WoColourPaint(WoColour(255, 255, 0)),
      ]);
      expect((s[0].isStroked, s[0].strokeWidth, s[0].opacity), (true, 1, 1));
      expect((s[3].isStroked, s[3].strokeWidth), (false, 3));
      expect(s[3].dashes, <double>[20, 1]);
      expect(d.styleOf(d.root.elements.last).opacity, 0.5);
    });

    test('gradients', () {
      final WoDrawing d = _box('<defs><linearGradient id="a"><stop offset="0" stop-color="red"/>'
          '<stop offset="50%" style="stop-color:blue;stop-opacity:.5"/><stop offset=".2"/></linearGradient>'
          '<linearGradient id="b" xlink:href="#a" x1="10" y2="50%" gradientUnits="userSpaceOnUse" gradientTransform="scale(2)"/>'
          '<radialGradient id="c" href="#b" cx=".3" gradientUnits="objectBoundingBox"/><radialGradient id="loop" href="#loop"/></defs>'
          '<rect fill="url(#a)"/><rect fill="url(#b)"/><rect fill="url( \'#c\' )"/><rect fill="url(#no) red"/><rect fill="url(#loop)"/>');
      final List<WoDrawingPaint> paints = <WoDrawingPaint>[
        for (final WoDrawingElement e in d.root.elements.skip(1)) d.styleOf(e).fill,
      ];
      final WoGradientPaint a = paints[0] as WoGradientPaint;
      expect(a.stops, <(WoColour, double)>[
        (const WoColour(255, 0, 0), 0), (const WoColour(0, 0, 255, alpha: 128), 0.5), (WoColour.black, 0.5), //
      ]);
      expect((a.isRadial, a.ofBounds, a.start, a.end), (false, true, const WoDrawingPoint(0, 0), const WoDrawingPoint(1, 0)));
      final WoGradientPaint b = paints[1] as WoGradientPaint;
      expect((b.ofBounds, b.start, b.end, b.matrix.a, b.stops.length),
          (false, const WoDrawingPoint(10, 0), const WoDrawingPoint(200, 50), 2, 3));
      final WoGradientPaint c = paints[2] as WoGradientPaint;
      expect((c.isRadial, c.start, c.end, c.radius), (true, const WoDrawingPoint(0.3, 0.5), const WoDrawingPoint(0.3, 0.5), 0.5));
      expect(paints[3], const WoColourPaint(WoColour(255, 0, 0)));
      expect(paints[4], isA<WoNoPaint>());
    });
  });

  group('bounds', () {
    WoDrawingRect? bounds(String content, {bool withStroke = false}) {
      final WoDrawing d = _box(content);
      return d.boundsOf(d.root.elements.last, withStroke: withStroke);
    }

    test('shapes', () {
      expect(bounds('<rect x="1" y="2" width="3" height="4"/>'), _near(1, 2, 3, 4));
      expect(bounds('<rect x="10%" y="10%" width="10%" height="10%" rx="2"/>'), _near(20, 10, 20, 10));
      expect(bounds('<circle cx="10" cy="20" r="5"/>'), _near(5, 15, 10, 10));
      expect(bounds('<ellipse cx="10" cy="20" rx="5" ry="2"/>'), _near(5, 18, 10, 4));
      expect(bounds('<line x1="10" y1="20" x2="0" y2="30" stroke="red" stroke-width="2"/>', withStroke: true),
          _near(-1, 19, 12, 12));
      expect(bounds('<polygon points="0,0 10,0,10-5 3"/>'), _near(0, -5, 10, 5));
      expect(bounds('<rect width="0" height="4"/>'), isNull);
      expect(bounds('<image x="1" y="2" width="3" height="4"/>'), _near(1, 2, 3, 4));
    });

    test('transformations and groups', () {
      expect(bounds('<g transform="translate(10 0)"><rect width="4" height="2" transform="rotate(90)"/>'
          '<rect x="20" width="1" height="1"/><rect x="99" width="1" height="1" display="none"/></g>'), _near(8, 0, 23, 4));
      expect(bounds('<rect width="10" height="10" transform="rotate(45)"/>'),
          _near(-math.sqrt(50), 0, math.sqrt(200), math.sqrt(200)));
      // stretched into its place, in the middle, and at its beginning
      expect(bounds('<svg x="10" width="40" height="20" viewBox="0 0 10 10"><rect width="10" height="10"/></svg>'),
          _near(20, 0, 20, 20));
      expect(bounds('<svg x="10" width="40" height="20" viewBox="0 0 10 10" preserveAspectRatio="none"><rect width="10" height="10"/></svg>'),
          _near(10, 0, 40, 20));
    });

    test('use and symbol', () {
      const String defs = '<defs><rect id="r" x="1" width="4" height="2"/>'
          '<symbol id="s" viewBox="0 0 10 10"><rect width="10" height="10"/></symbol></defs>';
      expect(bounds('$defs<use href="#r" x="10" y="5"/>'), _near(11, 5, 4, 2));
      expect(bounds('$defs<use xlink:href="#s" x="10" width="20" height="20" transform="scale(2)"/>'), _near(20, 0, 40, 40));
      expect(bounds('<g id="self"><rect width="1" height="1"/><use href="#self"/></g>'), _near(0, 0, 1, 1));
      expect(bounds('<use href="#nothing"/>'), isNull);
      // two that show each other end
      expect(bounds('<g id="a"><use href="#b"/></g><g id="b"><use href="#a"/><rect width="1" height="1"/></g>'), isNotNull);
    });

    test('text', () {
      final WoDrawing d = _box('<text x="100" y="50" font-size="10">\n  Hello  <tspan font-size="20">x</tspan> y</text>'
          '<text x="100" y="50" font-size="10" text-anchor="middle">abcd<tspan x="100" dy="12">ef</tspan></text>');
      d.measureText = (String text, WoDrawingStyle style) => text.length * style.fontSize;
      expect(<(String, double, double)>[
        for (final WoDrawingItem i in d.items) ...i.runs.map((WoDrawingTextRun r) => (r.text, r.x, r.y)),
      ], <(String, double, double)>[
        ('Hello ', 100, 50), ('x', 160, 50), (' y', 180, 50), ('abcd', 80, 50), ('ef', 90, 62), //
      ]);
      expect(d.root.elements.last.text, 'abcd\nef');
    });
  });

  group('at a point', () {
    test('inside, outline and gaps', () {
      final WoDrawing d = _box('<rect id="back" width="100" height="100"/>'
          '<rect id="frame" x="10" y="10" width="50" height="50" fill="none" stroke="red" stroke-width="4"/>'
          '<path id="line" d="M70 10L90 30" fill="none" stroke="red"/>'
          '<circle id="hidden" cx="50" cy="50" r="50" visibility="hidden"/>'
          '<rect id="nothing" width="100" height="100" fill="none"/>');
      String? at(double x, double y, [double tolerance = 0]) => d.elementAt(x, y, tolerance: tolerance)?.id;
      expect((at(5, 5), at(11, 30), at(8.5, 30), at(30, 30), at(150, 5)), ('back', 'frame', 'frame', 'back', null));
      expect((at(80, 20), at(82, 18), at(103, 50, 4)), ('line', 'back', 'back'));
      // what is at the point itself goes before what is near it
      expect(at(83, 20, 5), 'back');
    });

    test('groups', () {
      final WoDrawing d = _box('<g id="g"><g id="h"><rect id="a" width="10" height="10"/></g><rect id="b" x="20" width="10" height="10"/></g>'
          '<rect id="c" x="40" width="10" height="10"/>');
      final WoDrawingElement g = d.elementById('g')!;
      expect(d.elementAt(5, 5)!.id, 'a');
      expect(d.elementAt(5, 5, within: d.root)!.id, 'g');
      expect(d.elementAt(5, 5, within: g)!.id, 'h');
      expect(d.elementAt(45, 5, within: g), isNull);
      List<String?> inside(WoDrawingRect r, [WoDrawingElement? within]) =>
          d.elementsIn(r, within: within).map((WoDrawingElement e) => e.id).toList();
      expect(inside(const WoDrawingRect(0, 0, 30, 10)), <String>['g']);
      expect(inside(const WoDrawingRect(15, 0, 40, 10)), <String>['c']);
      expect(inside(const WoDrawingRect(15, 0, 40, 10), g), <String>['b']);
    });

    test('clipped and shown by use', () {
      final WoDrawing d = _box('<defs><clipPath id="half"><rect width="50" height="100"/></clipPath><rect id="r" width="10" height="10"/></defs>'
          '<g clip-path="url(#half)"><rect id="a" x="40" width="20" height="10"/></g>'
          '<use id="u" href="#r" x="100"/>');
      expect((d.elementAt(45, 5)?.id, d.elementAt(55, 5), d.elementAt(105, 5)?.id), ('a', null, 'u'));
      expect(d.itemsOf(d.elementById('r')!), isEmpty);
    });
  });
}
