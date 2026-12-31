// Reads the SVG files listed in a file (one path each line) or in a directory and
// checks that they come back unchanged, that every element can be moved, resized and
// turned, with the bounds that follow from it, and that undo gives the same text again.
//
//   dart run tool/check_files.dart DIR_OR_LIST [--dump out.html]
//
// With --dump it also writes a page that compares outlines, transformations and paints with
// those of the browser that shows it: chrome --headless --dump-dom out.html
import 'dart:convert';
import 'dart:io';

import 'package:wo_drawing/wo_drawing.dart';
import 'package:xml/xml.dart';

void main(List<String> args) {
  final List<File> files = FileSystemEntity.isDirectorySync(args.first)
      ? Directory(args.first)
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.toLowerCase().endsWith('.svg'))
          .toList()
      : <File>[for (final String line in File(args.first).readAsLinesSync()) if (line.isNotEmpty) File(line)];
  int problems = 0;
  void report(File file, String what) {
    problems++;
    stdout.writeln('${file.path}: $what');
  }

  final List<Map<String, Object?>> dump = <Map<String, Object?>>[];
  for (final File file in files) {
    final WoDrawing? drawing = WoDrawing.read(file.readAsBytesSync());
    if (drawing == null) {
      report(file, 'not read');
      continue;
    }
    final String text = drawing.write();
    try {
      final String source = file.readAsStringSync();
      if (!source.contains('<!ENTITY')) {
        final String a = _canonical(XmlDocument.parse(source).rootElement, isRoot: true);
        final String b = _canonical(XmlDocument.parse(text).rootElement, isRoot: true);
        if (a != b) report(file, 'comes back changed');
      }
    } on FormatException {
      // no UTF-8
    }
    if (WoDrawing.parse(text)?.write() != text) report(file, 'comes back changed the second time');
    if (args.contains('--dump')) dump.add(_describe(file, drawing, text));

    final WoDrawingHistory history = WoDrawingHistory(drawing);
    final double size = drawing.viewBox.width + drawing.viewBox.height;
    final List<WoDrawingElement> elements = <WoDrawingElement>[
      ...drawing.root.elements,
      for (final WoDrawingElement e in drawing.root.elements) ...e.elements,
    ].where((WoDrawingElement e) => drawing.boundsOf(e) != null).take(60).toList();
    for (final WoDrawingElement e in elements) {
      final List<WoDrawingItem> before = drawing.itemsOf(e);
      for (final WoDrawingMatrix m in <WoDrawingMatrix>[
        const WoDrawingMatrix.translation(10, -5),
        const WoDrawingMatrix.scaling(2, 0.5),
        WoDrawingMatrix.rotation(30, cx: 5),
      ]) {
        history.apply(WoTransformElements(<WoDrawingElement>[e], m));
        final List<WoDrawingItem> after = drawing.itemsOf(e);
        if (after.length != before.length) report(file, '<${e.name}> shows ${after.length} of ${before.length} items');
        for (int i = 0; i < after.length && i < before.length; i++) {
          final WoDrawingRect? a = _exact(before[i], m), b = _exact(after[i], WoDrawingMatrix.identity);
          if (a == null || b == null) continue;
          final double off = <double>[a.left - b.left, a.top - b.top, a.right - b.right, a.bottom - b.bottom]
              .fold(0, (double sum, double v) => sum + v.abs());
          if (off > 1e-4 * size) report(file, '<${before[i].source.name}> in <${e.name}> is off by $off after $m');
        }
        history.undo();
      }
      history.apply(WoSetStyle(<WoDrawingElement>[e], const <String, String?>{'fill': '#010203', 'opacity': '0.5'}));
      for (final WoDrawingItem item in drawing.itemsOf(e)) {
        if (item.element == item.source && item.style.fill != const WoColourPaint(WoColour(1, 2, 3))) {
          report(file, '<${item.source.name}> in <${e.name}> has another colour');
        }
      }
      history.undo();
      history.apply(WoDeleteElements(<WoDrawingElement>[e]));
      history.undo();
      if (drawing.write() != text) {
        report(file, 'undo leaves a change of <${e.name}>');
        break;
      }
    }
  }
  if (args.contains('--dump')) {
    final String data = jsonEncode(dump).replaceAll('</', r'<\/');
    File(args.last).writeAsStringSync(_page.replaceFirst('DATA', data));
  }
  stdout.writeln('${files.length} files, $problems problems');
}

WoDrawingRect? _exact(WoDrawingItem item, WoDrawingMatrix m) {
  final WoDrawingMatrix all = m.times(item.matrix);
  return item.path?.transformed(all).bounds;
}

String _canonical(XmlElement e, {bool isRoot = false}) {
  final List<String> attributes = <String>[
    for (final XmlAttribute a in e.attributes)
      if (!isRoot || !a.name.qualified.startsWith('xmlns')) '${a.name.qualified}=${a.value}',
  ];
  return '<${e.name.qualified} $attributes>${e.children.map((XmlNode n) => n is XmlElement ? _canonical(n) : n is XmlText ? n.value : n.toXmlString()).join()}</>';
}

Map<String, Object?> _describe(File file, WoDrawing drawing, String text) {
  final List<WoDrawingElement> all = <WoDrawingElement>[];
  void add(WoDrawingElement e) {
    all.add(e);
    e.elements.forEach(add);
  }

  add(drawing.root);
  String colour(WoDrawingPaint p) => switch (p) {
        WoColourPaint(colour: final WoColour c) =>
          c.alpha == 255 ? 'rgb(${c.red}, ${c.green}, ${c.blue})' : 'alpha',
        WoNoPaint() => 'none',
        _ => 'other',
      };
  final Map<WoDrawingElement, int> at = <WoDrawingElement, int>{for (int i = 0; i < all.length; i++) all[i]: i};
  return <String, Object?>{
    'file': file.path,
    'svg': text,
    'items': <Object?>[
      for (final WoDrawingItem i in drawing.items)
        if (i.path != null && i.element == i.source)
          <Object?>[
            at[i.source],
            <double>[
              if (i.path!.bounds case final WoDrawingRect b) ...<double>[b.left, b.top, b.width, b.height],
            ],
            <double>[i.matrix.a, i.matrix.b, i.matrix.c, i.matrix.d, i.matrix.e, i.matrix.f],
            colour(i.style.fill),
            colour(i.style.stroke),
            i.style.strokeWidth,
            i.style.evenOdd ? 'evenodd' : 'nonzero',
            i.style.fillOpacity,
            _inside(i),
          ],
    ],
  };
}

// Points in the bounds, and which of them are inside.
List<List<double>> _inside(WoDrawingItem item) {
  final WoDrawingRect b = item.path!.bounds!;
  final double fine = 1e-4 * (b.width + b.height);
  return <List<double>>[
    for (int i = 0; i < 49 && b.width > 0 && b.height > 0; i++)
      if (WoDrawingPoint(b.left + b.width * (i % 7 + 0.5371) / 7, b.top + b.height * (i ~/ 7 + 0.4713) / 7)
          case final WoDrawingPoint p)
        // those very near to the line are left out
        if (item.path!.distanceTo(p.x, p.y, tolerance: fine) > 20 * fine)
          <double>[p.x, p.y, if (item.path!.contains(p.x, p.y, evenOdd: item.style.evenOdd, tolerance: fine)) 1 else 0],
  ];
}

const String _page = r'''<!DOCTYPE html><meta charset="utf-8"><body><pre id="out"></pre><script>
const out = [], data = DATA;
let count = 0, tested = 0;
for (const d of data) {
  const frame = document.createElement('div');
  document.body.append(frame);
  const root = new DOMParser().parseFromString(d.svg, 'image/svg+xml').documentElement;
  const shadow = frame.attachShadow({mode: 'open'});
  shadow.append(document.importNode(root, true));
  const svg = shadow.firstChild, all = [svg, ...svg.querySelectorAll('*')];
  const tell = (e, t) => out.push(d.file + ' <' + e.tagName + ' ' + (e.id || '') + '>: ' + t);

  for (const [n, box, m, fill, stroke, width, rule, opacity, points] of d.items) {
    const e = all[n]; count++;
    if (!e || !e.getBBox) { out.push(d.file + ': ' + n + ' is nothing'); continue; }
    const b = e.getBBox(), size = Math.max(b.width, b.height, 1);
    const theirs = [b.x, b.y, b.width, b.height];
    if (theirs.some((v, i) => Math.abs(v - box[i]) > 0.003 * size + 1e-3 * Math.abs(v))) tell(e, 'box ' + box + ' / ' + theirs);
    const c = svg.getScreenCTM().inverse().multiply(e.getScreenCTM());
    if ([c.a, c.b, c.c, c.d, c.e, c.f].some((v, i) => Math.abs(v - m[i]) > 1e-3 * (1 + Math.abs(v)))) tell(e, 'matrix ' + m + ' / ' + [c.a, c.b, c.c, c.d, c.e, c.f]);
    const s = getComputedStyle(e);
    for (const [x, y, inside] of points) {
      const p = svg.createSVGPoint(); p.x = x; p.y = y; tested++;
      if (e.isPointInFill(p) != !!inside) tell(e, 'point ' + x + ' ' + y + ' ' + inside);
    }
    const paint = (name, ours) => {
      const t = s[name];
      if (ours == 'other' ? !t.startsWith('url') : ours == 'alpha' ? !t.startsWith('rgba') : t != ours && !(ours == 'none' && t.startsWith('url'))) tell(e, name + ' ' + ours + ' / ' + t);
    };
    paint('fill', fill); paint('stroke', stroke);
    if (Math.abs(parseFloat(s.strokeWidth) - width) > 1e-3 * (1 + width)) tell(e, 'width ' + width + ' / ' + s.strokeWidth);
    if (s.fillRule != rule) tell(e, 'rule ' + rule + ' / ' + s.fillRule);
    if (Math.abs(s.fillOpacity - opacity) > 1e-3) tell(e, 'opacity ' + opacity + ' / ' + s.fillOpacity);
  }
  frame.remove();
}
document.body.replaceChildren(document.createElement('pre'));
document.body.firstChild.textContent = count + ' shapes, ' + tested + ' points, ' + out.length + ' differ\n' + out.join('\n') + '\nEND';
</script>''';
