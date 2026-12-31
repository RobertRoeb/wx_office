// Order, groups, aligning, and gradients.
import 'package:test/test.dart';
import 'package:wo_drawing/wo_drawing.dart';

const String _ns = 'xmlns="http://www.w3.org/2000/svg"';

void main() {
  WoDrawing read(String content) => WoDrawing.parse('<svg $_ns viewBox="0 0 100 100">$content</svg>')!;
  String ids(WoDrawingElement parent) => parent.elements.map((WoDrawingElement e) => e.id).join(' ');

  test('order', () {
    final WoDrawing d = read('<rect id="a"/> <defs id="x"/><rect id="b"/><!--c--><rect id="c"/><rect id="d"/>');
    final WoDrawingHistory h = WoDrawingHistory(d);
    final String before = d.write();
    void order(List<String> which, WoDrawingOrder order, String expected) {
      final bool changed = ids(d.root) != expected;
      expect(h.apply(WoOrderElements(<WoDrawingElement>[for (final String id in which) d.elementById(id)!], order)), changed);
      expect(ids(d.root), expected);
    }

    order(<String>['a'], WoDrawingOrder.forward, 'b x a c d');
    order(<String>['a', 'b'], WoDrawingOrder.front, 'c x d b a');
    order(<String>['a', 'b'], WoDrawingOrder.forward, 'c x d b a');
    order(<String>['a', 'b'], WoDrawingOrder.backward, 'c x b a d');
    order(<String>['a', 'd'], WoDrawingOrder.back, 'a x d c b');
    while (h.canUndo) {
      h.undo();
    }
    expect(d.write(), before);
  });

  test('group and ungroup', () {
    final WoDrawing d = read('\n  <rect id="a" width="10" height="10"/>\n  <rect id="b" width="5" height="5"/>'
        '\n  <rect id="c" x="20" width="10" height="10"/>\n');
    final String before = d.write();
    final WoDrawingHistory h = WoDrawingHistory(d);
    final WoGroupElements edit = WoGroupElements(<WoDrawingElement>[d.elementById('c')!, d.elementById('a')!]);
    h.preview(edit);
    h.preview(null);
    expect(d.write(), before);
    h.apply(edit);
    expect(ids(d.root), 'b null');
    expect(ids(edit.group), 'a c');
    expect(d.write(), contains('\n  <g>\n    <rect id="a"'));
    expect(d.boundsOf(edit.group), const WoDrawingRect(0, 0, 30, 10));
    h.apply(WoUngroupElements(<WoDrawingElement>[edit.group]));
    expect(ids(d.root), 'b a c');
    h
      ..undo()
      ..undo();
    expect(d.write(), before);
    h.redo();
    expect(ids(edit.group), 'a c');
  });

  test('ungrouping changes nothing that is seen', () {
    for (final String transform in <String>['translate(5 6)', 'scale(2)', 'rotate(30) scale(2 1)']) {
      final WoDrawing d = read('<g transform="translate(3 0) scale(.5)"><g id="g" transform="$transform" fill="#ff0000" '
          'stroke="#0000ff" stroke-width="3" opacity=".5" style="stroke-linecap:round"><title>t</title>'
          '<rect id="a" x="1" y="2" width="8" height="4"/><path id="b" d="M1 1L9 5" fill="none" opacity=".5"/>'
          '<text id="t" x="3" y="9">Hi</text></g></g>');
      List<String> seen() => <String>[
            for (final WoDrawingItem i in d.items)
              <Object?>[
                i.source.id,
                i.path?.transformed(i.matrix).toSvg(),
                i.bounds(withStroke: true),
                i.opacity,
                i.style.fill,
                i.style.isFilled,
                i.style.stroke,
                i.style.cap,
              ].join('|'),
          ];
      final List<String> before = seen();
      final WoDrawingHistory h = WoDrawingHistory(d);
      expect(h.apply(WoUngroupElements(<WoDrawingElement>[d.elementById('g')!])), isTrue);
      expect(d.elementById('g'), isNull);
      expect(seen(), before, reason: transform);
      h.undo();
      expect(d.elementById('g')!.elements, hasLength(4));
    }
    final WoDrawing d = read('<g id="g" clip-path="url(#c)"><rect/></g><g id="u"/><use href="#u"/><rect id="r"/>');
    for (final String id in <String>['g', 'u', 'r']) {
      expect(d.canUngroup(d.elementById(id)!), isFalse);
    }
  });

  test('align and distribute', () {
    final WoDrawing d = read('<rect id="a" x="0" y="10" width="10" height="10"/>'
        '<g transform="scale(2)"><rect id="b" x="10" y="10" width="10" height="5"/></g>'
        '<circle id="c" cx="90" cy="50" r="5"/>');
    final WoDrawingHistory h = WoDrawingHistory(d);
    final List<WoDrawingElement> all = <WoDrawingElement>[for (final String id in <String>['c', 'a', 'b']) d.elementById(id)!];
    List<double> of(double Function(WoDrawingRect) value) =>
        <double>[for (final WoDrawingElement e in all) value(d.boundsOf(e)!)];
    void align(WoDrawingAlignment a, double Function(WoDrawingRect) value, double expected) {
      h.apply(WoAlignElements(all, a));
      expect(of(value), everyElement(closeTo(expected, 1e-6)));
      h.undo();
    }

    align(WoDrawingAlignment.left, (WoDrawingRect r) => r.left, 0);
    align(WoDrawingAlignment.centre, (WoDrawingRect r) => r.centre.x, 47.5);
    align(WoDrawingAlignment.right, (WoDrawingRect r) => r.right, 95);
    align(WoDrawingAlignment.top, (WoDrawingRect r) => r.top, 10);
    align(WoDrawingAlignment.middle, (WoDrawingRect r) => r.centre.y, 32.5);
    align(WoDrawingAlignment.bottom, (WoDrawingRect r) => r.bottom, 55);
    h.apply(WoAlignElements(<WoDrawingElement>[all.first], WoDrawingAlignment.centre, within: d.viewBox));
    expect(d.boundsOf(all.first)!.centre.x, closeTo(50, 1e-6));
    h.undo();

    h.apply(WoDistributeElements(all));
    // 95 wide, 40 of it shapes: two gaps of 27.5
    expect(of((WoDrawingRect r) => r.left), <Matcher>[closeTo(85, 1e-6), closeTo(0, 1e-6), closeTo(37.5, 1e-6)]);
    expect(h.apply(WoDistributeElements(all)), isFalse);
    h.apply(WoDistributeElements(all, vertical: true));
    expect(of((WoDrawingRect r) => r.top), <Matcher>[closeTo(45, 1e-6), closeTo(10, 1e-6), closeTo(27.5, 1e-6)]);
    expect(h.apply(WoDistributeElements(all.sublist(1))), isFalse);
  });

  test('gradients', () {
    final WoDrawing d = read('<rect id="a" width="10" height="10" fill="#ff0000" fill-opacity=".5"/>'
        '<g id="g"><circle id="b" r="5"/><text id="t">x</text></g>');
    final String before = d.write();
    final WoDrawingHistory h = WoDrawingHistory(d);
    final List<(WoColour, double)> stops = WoDrawingGradient.parseStops('#ff0000, #00ff00, #0000ff80')!;
    expect(WoDrawingGradient.writeStops(stops), '#ff0000 0%, #00ff00 50%, #0000ff80 100%');
    final List<WoDrawingElement> both = <WoDrawingElement>[d.elementById('a')!, d.elementById('g')!];
    h.apply(WoSetGradient(both, WoDrawingGradient(stops, angle: 90)));
    WoGradientPaint fill(String id) => d.styleOf(d.elementById(id)!).fill as WoGradientPaint;
    expect(fill('a').stops, stops);
    expect(fill('a').angle, 90);
    expect(fill('b').element, same(fill('a').element));
    expect(d.styleOf(both.first).fillOpacity, 1);
    expect(d.styleOf(d.elementById('t')!).fill, isA<WoColourPaint>());
    expect(d.root.elements.first.name, 'defs');

    // other colours, the same direction; the old one is still used by the circle
    h.apply(WoSetGradient(<WoDrawingElement>[both.first], WoDrawingGradient(stops.sublist(1))));
    expect(fill('a').angle, 90);
    expect(fill('a').stops.first.$2, 0.5);
    expect(d.root.elements.first.elements, hasLength(2));
    h.apply(WoSetGradient(both, WoDrawingGradient(stops, isRadial: true)));
    expect(fill('b').radius, 0.5);
    expect(d.root.elements.first.elements, hasLength(1));
    for (final double angle in <double>[0, 45, 135, 200, 315]) {
      h.apply(WoSetGradient(both, WoDrawingGradient(stops, angle: angle)));
      expect(fill('a').angle, angle);
    }
    h.apply(WoSetStyle(both, <String, String?>{'fill': '#00ff00'}));
    expect(d.root.elements.first.elements, isEmpty);
    while (h.canUndo) {
      h.undo();
    }
    expect(d.write(), before);
    for (final String bad in <String>['', '#ff0000', '#ff0000, what', '#ff0000 x, #000000']) {
      expect(WoDrawingGradient.parseStops(bad), isNull, reason: bad);
    }
    expect(WoDrawingGradient.parseStops('rgb(1, 2, 3) 20%, red 10%'),
        <(WoColour, double)>[(const WoColour(1, 2, 3), 0.2), (const WoColour(255, 0, 0), 0.2)]);
  });

  test('a gradient of another program keeps its place', () {
    final WoDrawing d = read('<radialGradient id="f" gradientUnits="userSpaceOnUse" cx="5" cy="6" r="7" fx="4" '
        'gradientTransform="scale(2 1)" spreadMethod="reflect"><stop/><stop offset="1"/></radialGradient>'
        '<rect id="a" width="10" height="10" fill="url(#f)"/>');
    final WoDrawingHistory h = WoDrawingHistory(d);
    final WoDrawingElement a = d.elementById('a')!;
    final WoGradientPaint old = d.styleOf(a).fill as WoGradientPaint;
    h.apply(WoSetGradient(<WoDrawingElement>[a], WoDrawingGradient(old.stops.reversed.toList(), isRadial: true)));
    final WoGradientPaint now = d.styleOf(a).fill as WoGradientPaint;
    expect(<Object>[now.start, now.end, now.radius, now.ofBounds, now.matrix, now.spread],
        <Object>[old.start, old.end, old.radius, old.ofBounds, old.matrix, old.spread]);
    expect(d.elementById('f'), isNotNull);
  });
}
