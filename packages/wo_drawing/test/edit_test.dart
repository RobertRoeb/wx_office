// The edits of a drawing, undo and redo.
import 'package:test/test.dart';
import 'package:wo_drawing/wo_drawing.dart';

const String _ns = 'xmlns="http://www.w3.org/2000/svg"';

void main() {
  late WoDrawing drawing;
  late WoDrawingHistory history;

  void open(String content) {
    drawing = WoDrawing.parse('<svg $_ns viewBox="0 0 200 100">$content</svg>')!;
    history = WoDrawingHistory(drawing);
  }

  String content() {
    final String svg = drawing.write();
    return svg.substring(svg.indexOf('>') + 1, svg.length - 6);
  }

  WoDrawingElement first() => drawing.root.elements.first;

  // Applies [edit] and returns the content; checks that undo and redo give the same again.
  String apply(WoDrawingEdit edit) {
    final String before = drawing.write();
    history.apply(edit);
    final String after = drawing.write();
    history.undo();
    expect(drawing.write(), before);
    history.redo();
    expect(drawing.write(), after);
    return content();
  }

  test('insert and delete', () {
    drawing = WoDrawing(100, 50);
    history = WoDrawingHistory(drawing);
    final WoDrawingElement a = WoDrawingElement.rectangle(1, 2, 3.5, 4, radius: 1, style: <String, String>{'fill': 'red'});
    final WoDrawingElement b = WoDrawingElement.ellipse(5, 5, 2, 1);
    apply(WoInsertElements(<WoDrawingElement>[a]));
    expect(
        apply(WoInsertElements(<WoDrawingElement>[b], before: a)),
        '\n  <ellipse cx="5" cy="5" rx="2" ry="1"/>'
        '\n  <rect x="1" y="2" width="3.5" height="4" rx="1" fill="red"/>\n');
    final WoDrawingElement line = WoDrawingElement.line(0, 0, 9, 9);
    apply(WoInsertElements(<WoDrawingElement>[
      WoDrawingElement.group(<WoDrawingElement>[
        WoDrawingElement.polygon(const <WoDrawingPoint>[WoDrawingPoint(0, 0), WoDrawingPoint(1, 0), WoDrawingPoint(1, 1)]),
        WoDrawingElement.path(WoDrawingPath.parse('M0 0h5')),
      ]),
    ]));
    final WoDrawingElement group = drawing.root.elements.last;
    apply(WoInsertElements(<WoDrawingElement>[line], parent: group));
    expect(line.parent, group);
    apply(WoDeleteElements(<WoDrawingElement>[a, line]));
    expect((drawing.contains(a), drawing.contains(line), a.parent), (false, false, null));
    expect(drawing.root.elements.map((WoDrawingElement e) => e.name), <String>['ellipse', 'g']);
    history.undo();
    expect((drawing.contains(line), line.parent), (true, group));
    // what is there already is not inserted again
    expect(history.apply(WoInsertElements(<WoDrawingElement>[a])), isFalse);
    expect(WoDrawing.parse(drawing.write())!.items, hasLength(5));
  });

  test('ids of a copy', () {
    open('<g id="a" fill="url(#p)"><linearGradient id="p"/><use href="#a"/><use href="#q"/></g><rect id="a-2"/><path id="q"/>');
    apply(WoInsertElements(<WoDrawingElement>[first().copy()]));
    expect(drawing.root.elements.last.toString(),
        '<g id="a-3" fill="url(#p-2)"><linearGradient id="p-2"/><use href="#a-3"/><use href="#q"/></g>');
  });

  group('transform', () {
    const WoDrawingMatrix move = WoDrawingMatrix.translation(10, 5);
    const WoDrawingMatrix grow = WoDrawingMatrix.scaling(2, 3);

    String after(String element, WoDrawingMatrix matrix) {
      open(element);
      final WoDrawingRect bounds = drawing.boundsOf(first())!;
      apply(WoTransformElements(<WoDrawingElement>[first()], matrix));
      // whatever way it was written: it is where it belongs
      if (matrix.b == 0) {
        final WoDrawingRect now = drawing.boundsOf(first())!, wanted = bounds.transformed(matrix);
        for (final (double a, double b) in <(double, double)>[
          (now.left, wanted.left), (now.top, wanted.top), (now.right, wanted.right), (now.bottom, wanted.bottom), //
        ]) {
          expect(a, closeTo(b, 1e-3), reason: '$element $matrix');
        }
      }
      return content();
    }

    test('changes the numbers where it can', () {
      expect(after('<rect x="1" y="1" width="4" height="4" rx="1"/>', move), '<rect x="11" y="6" width="4" height="4" rx="1"/>'
          .replaceFirst('width="4" height="4" rx="1"', 'width="4" height="4" rx="1"'));
      expect(after('<rect width="4" height="4" rx="1"/>', grow), '<rect width="8" height="12" rx="1" x="0" y="0"/>');
      expect(after('<rect width="4" height="4"/>', const WoDrawingMatrix.scaling(-1, 1, cx: 10)),
          '<rect width="4" height="4" x="16" y="0"/>');
      expect(after('<circle cx="5" cy="5" r="2"/>', const WoDrawingMatrix.scaling(2, 2)), '<circle cx="10" cy="10" r="4"/>');
      expect(after('<ellipse rx="2" ry="1"/>', grow), '<ellipse rx="4" ry="3" cx="0" cy="0"/>');
      expect(after('<line x2="4" y2="1" stroke="red"/>', move), '<line x2="14" y2="6" stroke="red" x1="10" y1="5"/>');
      expect(after('<polygon points="0,0 4,0 4,4"/>', move), '<polygon points="10 5 14 5 14 9"/>');
      expect(after('<path d="M0 0h4v4"/>', grow), '<path d="M0 0L8 0L8 12"/>');
      expect(after('<image width="4" height="2"/>', const WoDrawingMatrix.scaling(2, 2)), '<image width="8" height="4" x="0" y="0"/>');
      expect(after('<text x="1" y="9">a<tspan x="1" y="20">b</tspan></text>', move),
          '<text x="11" y="14">a<tspan x="11" y="25">b</tspan></text>');
    });

    test('otherwise as transform', () {
      expect(after('<circle cx="5" cy="5" r="2"/>', grow), '<circle cx="5" cy="5" r="2" transform="matrix(2 0 0 3 0 0)"/>');
      expect(after('<image width="4" height="2"/>', grow), contains('transform="matrix(2 0 0 3 0 0)"'));
      expect(after('<text x="1" y="9">a</text>', grow), contains('transform="matrix(2 0 0 3 0 0)"'));
      expect(after('<rect width="50%" height="4"/>', grow), contains('transform='));
      expect(after('<rect width="4" height="4" style="transform:translate(1px,2px)"/>', WoDrawingMatrix.rotation(90)),
          '<rect width="4" height="4" style="transform:matrix(0 1 -1 0 -2 1)"/>');
      // a gradient or clip path that has the coordinates of the element
      const String defs = '<linearGradient id="g" gradientUnits="userSpaceOnUse"><stop/><stop/></linearGradient><linearGradient id="b"><stop/><stop/></linearGradient>';
      expect(after('<rect fill="url(#g)" width="4" height="4"/>$defs', move), startsWith('<rect fill="url(#g)" width="4" height="4" transform="translate(10 5)"/>'));
      expect(after('<rect fill="url(#b)" width="4" height="4"/>$defs', move), startsWith('<rect fill="url(#b)" width="4" height="4" x="10" y="5"/>'));
    });

    test('turned, and back', () {
      expect(after('<rect x="10" y="10" width="20" height="10"/>', WoDrawingMatrix.rotation(90, cx: 20, cy: 15)),
          '<rect x="10" y="10" width="20" height="10" transform="matrix(0 1 -1 0 35 -5)"/>');
      // resized as it is seen: its other side grows
      expect(apply(WoTransformElements(<WoDrawingElement>[first()], const WoDrawingMatrix.scaling(1, 2))), contains('width="40" height="10"'));
      apply(WoTransformElements(<WoDrawingElement>[first()], WoDrawingMatrix.rotation(-90, cx: 20, cy: 30)));
      expect(content(), isNot(contains('matrix')));
    });

    test('in groups', () {
      open('<g transform="scale(2)"><rect width="4" height="4"/><g><title>x</title><path d="M0 0h1"/></g></g>');
      expect(apply(WoTransformElements(<WoDrawingElement>[first()], move)),
          '<g transform="scale(2)"><rect width="4" height="4" x="5" y="2.5"/><g><title>x</title><path d="M5 2.5L6 2.5"/></g></g>');
      open('<g><rect width="4" height="4"/><foo/></g>');
      expect(apply(WoTransformElements(<WoDrawingElement>[first()], move)), startsWith('<g transform="translate(10 5)">'));
      // shown a second time in the group
      open('<g><path id="p" d="M0 0h1"/><use href="#p" x="9"/></g>');
      expect(apply(WoTransformElements(<WoDrawingElement>[first()], move)), startsWith('<g transform="translate(10 5)"><path id="p" d="M0 0h1"/>'));
      // a group and something in it: moved once
      open('<g><rect width="4" height="4"/></g>');
      expect(apply(WoTransformElements(<WoDrawingElement>[first(), first().elements.first], move)), contains('x="10" y="5"'));
      expect(history.apply(const WoTransformElements(<WoDrawingElement>[], move)), isFalse);
      expect(history.apply(WoTransformElements(<WoDrawingElement>[first()], const WoDrawingMatrix.scaling(0, 1))), isFalse);
    });
  });

  group('style', () {
    test('where the element has it', () {
      open('<style>.a{fill:red}</style><rect fill="red"/><rect style="fill:red;stroke:blue" fill="lime"/><rect class="a"/>');
      final List<WoDrawingElement> all = drawing.root.elements.skip(1).toList();
      apply(WoSetStyle.fill(all, const WoColour(1, 2, 3)));
      expect(content(), endsWith('<rect fill="#010203"/><rect style="fill:#010203;stroke:blue" fill="lime"/><rect class="a" style="fill:#010203"/>'));
      expect(all.map((WoDrawingElement e) => drawing.styleOf(e).fill), everyElement(const WoColourPaint(WoColour(1, 2, 3))));
      apply(WoSetStyle(all.sublist(0, 2), const <String, String?>{'fill': null, 'stroke': null}));
      expect(content(), contains('<rect/><rect/>'));
    });

    test('opacity', () {
      open('<g fill-opacity=".5"><rect/></g>');
      final WoDrawingElement rect = first().elements.first;
      apply(WoSetStyle.fill(<WoDrawingElement>[rect], const WoColour(255, 0, 0, alpha: 51)));
      expect(rect.toString(), '<rect fill="#ff0000" fill-opacity="0.2"/>');
      apply(WoSetStyle.fill(<WoDrawingElement>[rect], const WoColour(255, 0, 0)));
      expect(rect.toString(), '<rect fill="#ff0000" fill-opacity="1"/>');
      apply(WoSetStyle.stroke(<WoDrawingElement>[rect], null));
      expect(drawing.styleOf(rect).isStroked, isFalse);
    });

    test('of a group', () {
      open('<g><defs><path id="p"/></defs><rect fill="red"/><g><path/></g></g>');
      expect(apply(WoSetStyle(<WoDrawingElement>[first()], const <String, String?>{'fill': 'blue', 'opacity': '0.5'})),
          '<g opacity="0.5"><defs><path id="p"/></defs><rect fill="blue"/><g><path fill="blue"/></g></g>');
    });
  });

  test('text', () {
    drawing = WoDrawing(100, 50);
    history = WoDrawingHistory(drawing);
    final WoDrawingElement text = WoDrawingElement.text(10, 20, 'a < b', fontSize: 10);
    apply(WoInsertElements(<WoDrawingElement>[text]));
    expect(text.toString(), '<text x="10" y="20" font-size="10">a &lt; b</text>');
    apply(WoSetText(text, 'one\n\n two'));
    expect(text.text, 'one\n\n two');
    expect(text.toString(), '<text x="10" y="20" font-size="10" xml:space="preserve"><tspan x="10" y="20">one</tspan>'
        '<tspan x="10" y="32"/><tspan x="10" y="44"> two</tspan></text>');
    expect(WoDrawing.parse(drawing.write())!.root.elements.single.text, 'one\n\n two');
  });

  test('attributes and the size of the drawing', () {
    open('<path d="M0 0h1" id="a"/>');
    apply(WoSetAttributes.path(first(), WoDrawingPath.parse('M1 1L2 2')));
    expect(apply(WoSetAttributes(first(), const <String, String?>{'id': null, 'fill': 'red'})), '<path d="M1 1L2 2" fill="red"/>');
    apply(const WoResizeDrawing(400, 50));
    expect((drawing.width, drawing.height, drawing.viewBox), (400, 50, const WoDrawingRect(0, 0, 400, 50)));
    apply(const WoResizeDrawing(800, 100, scale: true));
    expect((drawing.width, drawing.height, drawing.viewBox), (800, 100, const WoDrawingRect(0, 0, 400, 50)));
  });

  test('history: groups, preview, the last step again, saved', () {
    open('<rect width="4" height="4"/>');
    final WoDrawingElement rect = first();
    int calls = 0;
    history.addListener(() => calls++);
    WoDrawingEdit moved(double x) => WoTransformElements(<WoDrawingElement>[rect], WoDrawingMatrix.translation(x, 0));
    double left() => drawing.boundsOf(rect)!.left;

    history.preview(moved(5));
    history.preview(moved(7));
    expect((left(), history.isPreview, history.canUndo, history.isModified, calls), (7, true, false, false, 2));
    history.preview(null);
    expect((left(), content()), (0, '<rect width="4" height="4"/>'));
    history.preview(moved(5));
    history.apply(moved(6));
    expect((left(), history.isPreview, history.isModified), (6, false, true));

    history.apply(WoDrawingEditGroup(<WoDrawingEdit>[moved(1), WoSetStyle.fill(<WoDrawingElement>[rect], null), moved(1)]));
    expect(left(), 8);
    history.replaceLast(moved(20));
    expect((left(), drawing.styleOf(rect).isFilled), (26, true));
    history.markSaved();
    history.undo();
    expect((left(), history.isModified, history.canRedo), (6, true, true));
    history.redo();
    expect(history.isModified, isFalse);
    history.undo();
    history.apply(moved(1));
    expect((history.canRedo, history.isModified), (false, true));
    history.undo();
    history.undo();
    expect((left(), history.canUndo, history.isModified), (0, false, true));
    // nothing changed: no step
    expect((history.apply(moved(0)), history.canUndo), (false, false));
  });
}
