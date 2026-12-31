// Copies of elements as a drawing, dashes, and the parts of a matrix.
import 'package:test/test.dart';
import 'package:wo_drawing/wo_drawing.dart';

const String _ns = 'xmlns="http://www.w3.org/2000/svg"';

void main() {
  test('copy and paste', () {
    final WoDrawing d = WoDrawing.parse('<svg $_ns viewBox="0 0 100 100"><style>.a{fill:url(#g)}</style>'
        '<defs><linearGradient id="g" href="#h"/><linearGradient id="h"><stop/><stop/></linearGradient><path id="no"/></defs>'
        '<g transform="translate(5 0)" opacity=".5"><rect id="r" class="a" x="1" y="2" width="3" height="4"/></g></svg>')!;
    final String svg = woCopyElements(d, <WoDrawingElement>[d.elementById('r')!]);
    expect(svg, allOf(contains('viewBox="6 2 3 4"'), contains('id="h"'), isNot(contains('id="no"')), isNot(contains('<style'))));
    final WoDrawingHistory h = WoDrawingHistory(d);
    final List<WoDrawingElement> pasted = woPasteElements(svg);
    expect(h.apply(WoInsertElements(pasted)), isTrue);
    expect(d.boundsOf(pasted.last), const WoDrawingRect(6, 2, 3, 4));
    expect(d.styleOf(pasted.last.elements.first).fill, isA<WoGradientPaint>());
    expect(d.items.first.opacity, 0.5);
    h.undo();
    expect(d.items, hasLength(1));
    expect(woPasteElements('some text'), isEmpty);
    expect(woPasteElements('<svg $_ns fill="red"><path d="M0 0h1"/></svg>').single.toString(),
        '<g fill="red"><path d="M0 0h1"/></g>');
  });

  test('dashes', () {
    String dashed(String d, List<double> dashes, [double offset = 0]) =>
        WoDrawingPath.parse(d).dashed(dashes, offset: offset).toSvg();
    expect(dashed('M0 0H10', <double>[3, 2]), 'M0 0L3 0M5 0L8 0');
    expect(dashed('M0 0H10', <double>[3, 2], 4), 'M1 0L4 0M6 0L9 0');
    expect(dashed('M0 0H4V4', <double>[6, 1]), 'M0 0L4 0L4 2M4 3L4 4');
    expect(dashed('M0 0H4V4H0Z', <double>[9, 5]), 'M0 0L4 0L4 4L3 4M0 2L0 0');
    expect(dashed('M0 0H10', <double>[0, 0]), 'M0 0L10 0');
  });

  test('parts of a matrix', () {
    for (final String s in <String>[
      'scale(2 3)', 'scale(-1 1)', 'rotate(90)', 'rotate(30) scale(2 3)', 'skewX(30)', 'rotate(180)', //
      'matrix(1 2 3 4 5 6)', 'rotate(50) scale(-2 2)', 'scale(3)',
    ]) {
      final WoDrawingMatrix m = WoDrawingMatrix.parse(s);
      final ({double turnBefore, double x, double y, double turnAfter}) p = m.parts;
      const double degrees = 180 / 3.141592653589793;
      final WoDrawingMatrix again = WoDrawingMatrix.translation(m.e, m.f)
          .times(WoDrawingMatrix.rotation(p.turnAfter * degrees))
          .times(WoDrawingMatrix.scaling(p.x, p.y))
          .times(WoDrawingMatrix.rotation(p.turnBefore * degrees));
      expect(again.times(m.inverse!).isIdentity, isTrue, reason: s);
    }
  });
}
