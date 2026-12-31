/// The commands of the drawing program for programs (the MCP server): read a
/// drawing and change it.
///
/// | Command | Does |
/// | --- | --- |
/// | `drawing.info` | name, size, state, what the user has selected |
/// | `drawing.picture` | the drawing as PNG, to look at it |
/// | `drawing.read` | the elements with their numbers, places and attributes |
/// | `drawing.insert` | adds elements, given as SVG |
/// | `drawing.set` | attributes and style |
/// | `drawing.set_text` | the characters of a text |
/// | `drawing.gradient` | fills shapes with a gradient |
/// | `drawing.transform` | moves, scales, turns |
/// | `drawing.arrange` | order, groups, aligning, equal gaps |
/// | `drawing.delete` | removes elements |
/// | `drawing.resize` | the size of the drawing |
/// | `drawing.undo`, `drawing.redo` | the history |
///
/// An element is named by its number, which it keeps while the window is open. Lengths are units of
/// the drawing; every call is one step for Undo, or changes nothing if it
/// fails.
///
/// ```dart
/// final WoCommandRegistry registry = WoCommandRegistry()..addAll(woDrawingCommands(host));
/// await registry.call('drawing.insert', <String, Object?>{
///   'svg': '<circle cx="50" cy="50" r="40" fill="#ffc000"/>',
/// }, grant: WoGrant.edit);
/// ```
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wo_drawing/wo_drawing.dart';

/// What [woDrawingCommands] need from the window with the drawing.
abstract interface class WoDrawingHost {
  /// The drawing and its history; asked for with every call.
  WoDrawingHistory get history;

  /// What `drawing.info` tells besides the size: the name, ...
  Map<String, Object?> get drawingInfo;

  /// The elements that the user has selected.
  List<WoDrawingElement> get selection;

  /// The drawing as a PNG file, with [zoom] pixels for a unit.
  Future<Uint8List> renderDrawing(double zoom);
}

// The longest value of an attribute that is told without being asked for.
const int _longest = 300;
// The most elements in one answer.
const int _most = 400;

const WoParamSpec _elements = WoParamSpec('elements', WoParamType.string,
    description: 'The numbers of the elements (drawing.read), like "3 5 8"');

/// The commands for the drawing of [host], see the library `drawing`.
List<WoCommand<Object>> woDrawingCommands(WoDrawingHost host) {
  final _WoNumbers numbers = _WoNumbers();
  WoDrawing drawing() => host.history.drawing;
  List<WoDrawingElement> elements(WoParamReader p) => numbers.read(p, drawing());

  Map<String, Object?> done(List<WoDrawingElement> changed) => <String, Object?>{
        'elements': <Object?>[
          for (final WoDrawingElement e in changed)
            if (drawing().contains(e)) <String, Object?>{'element': numbers.of(e), ..._bounds(drawing(), e)},
        ],
      };

  Map<String, Object?> change(WoDrawingEdit edit, List<WoDrawingElement> changed) {
    host.history.apply(edit);
    return done(changed);
  }

  return <WoCommand<Object>>[
    WoDataCommand(
        id: 'drawing.info',
        label: 'drawing.info',
        access: WoAccess.read,
        description: 'Name, size in units and state of the drawing, and the elements that the user has selected',
        specs: const <WoParamSpec>[],
        run: (WoParamReader p) => <String, Object?>{
              for (final MapEntry<String, Object?> e in host.drawingInfo.entries)
                // (the folders of the user are only for programs that work with files)
                if (e.key != 'location' || (p.grant?.access.includes(WoAccess.files) ?? true)) e.key: e.value,
              ..._size(drawing()),
              'elements': _shown(drawing().root).length,
              'selected': host.selection.map(numbers.of).toList(),
              'modified': host.history.isModified,
            }),
    WoDataCommand(
        id: 'drawing.picture',
        label: 'drawing.picture',
        access: WoAccess.read,
        description: 'The drawing as a picture, to look at it and to check what was changed',
        specs: const <WoParamSpec>[
          WoParamSpec('zoom', WoParamType.integer,
              required: false, minimum: 1, maximum: 400, description: 'Percent; if left out 100, or less for a large drawing'),
        ],
        run: (WoParamReader p) async {
          final WoDrawing d = drawing();
          final double side = d.width > d.height ? d.width : d.height;
          int zoom = p.optionalInteger('zoom') ?? 100;
          // (never more than can be looked at)
          final double most = p.optionalInteger('zoom') == null ? 1600 : 4000;
          if (side * zoom / 100 > most) zoom = (most * 100 / side).floor().clamp(1, 400);
          return <String, Object?>{..._size(d), 'zoom': zoom, 'png': base64Encode(await host.renderDrawing(zoom / 100))};
        }),
    WoDataCommand(
        id: 'drawing.read',
        label: 'drawing.read',
        access: WoAccess.read,
        description: 'The elements of the drawing from the back to the front: number, kind (as in SVG), place '
            '(x, y, width, height), attributes and text; groups with what is in them. Definitions (gradients, clip '
            'paths) have no place. Long values end with "…"',
        specs: const <WoParamSpec>[
          WoParamSpec('elements', WoParamType.string, required: false, description: 'Only these, like "3 5"; all if left out'),
          WoParamSpec('from', WoParamType.integer,
              required: false, minimum: 0, description: 'How many to leave out at the beginning, for the rest of a long answer'),
          WoParamSpec('full', WoParamType.boolean, required: false, description: 'Whole values, however long they are'),
        ],
        run: (WoParamReader p) {
          final WoDrawing d = drawing();
          final List<WoDrawingElement> wanted =
              p.optionalString('elements') == null ? d.root.elements.toList() : elements(p);
          final int from = p.optionalInteger('from') ?? 0;
          int count = 0;
          Map<String, Object?> json(WoDrawingElement e) {
            count++;
            final bool isText = e.kind == WoDrawingKind.text;
            return <String, Object?>{
              'element': numbers.of(e),
              'kind': e.name,
              ..._bounds(d, e),
              if (e.attributes.isNotEmpty)
                'attributes': <String, Object?>{
                  for (final MapEntry<String, String> a in e.attributes.entries)
                    a.key: a.value.length > _longest && p.optionalBoolean('full') != true
                        ? '${a.value.substring(0, _longest)}…'
                        : a.value,
                },
              if (isText) 'text': e.text,
              if (!isText && e.elements.isNotEmpty) 'elements': e.elements.map(json).toList(),
            };
          }

          final List<Object?> result = <Object?>[];
          int next = from;
          while (next < wanted.length && count < _most) {
            result.add(json(wanted[next++]));
          }
          return <String, Object?>{
            'elements': result,
            if (next < wanted.length) ...<String, Object?>{'next': next, 'of': wanted.length},
          };
        }),
    WoDataCommand(
        id: 'drawing.insert',
        label: woTrMark('Draw'),
        description: 'Adds elements given as SVG, many in one call; coordinates are those of the drawing. Shapes (path, '
            'rect, circle, ellipse, line, polyline, polygon), text, g, image with data, and defs with gradients and clipPath '
            'look alike everywhere. Give colours and lines as attributes, not in a style sheet; no filters, masks, '
            'patterns, markers, scripts. Returns the numbers of the new elements',
        specs: const <WoParamSpec>[
          WoParamSpec('svg', WoParamType.string,
              description: 'One element or several, like <rect x="10" y="10" width="80" height="40" fill="#ffc000"/>; a '
                  'whole <svg> file, too'),
          WoParamSpec('group', WoParamType.integer, required: false, description: 'Number of a group they are put into'),
          WoParamSpec('before', WoParamType.integer,
              required: false, description: 'Number of the element behind which they are; in front of all others if left out'),
        ],
        run: (WoParamReader p) {
          final String text = p.string('svg').trim();
          if (RegExp(r'<(style|script|foreignObject)\b').hasMatch(text)) {
            throw const WoCommandException('drawing.insert: style, script and foreignObject are not possible, use attributes');
          }
          final List<WoDrawingElement> added = woPasteElements(RegExp(r'^<(\?xml|svg|!)').hasMatch(text)
              ? text
              : '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">$text</svg>');
          if (added.isEmpty) {
            throw const WoCommandException(
                'drawing.insert: "svg" must be well-formed SVG with an element or more', WoCommandError.failed);
          }
          final WoDrawing d = drawing();
          WoDrawingElement? named(String name) {
            final int? number = p.optionalInteger(name);
            return number == null ? null : numbers.find(p, number, d);
          }

          final WoDrawingElement? group = named('group'), before = named('before');
          if (group != null && group.kind != WoDrawingKind.group) {
            throw WoCommandException('drawing.insert: element ${p.integer('group')} is no group');
          }
          final WoDrawingElement? parent = group ?? before?.parent;
          if (before != null && !identical(before.parent, parent)) {
            throw const WoCommandException('drawing.insert: "before" is not in the group');
          }
          return change(WoInsertElements(added, parent: parent, before: before), added);
        }),
    WoDataCommand(
        id: 'drawing.set',
        label: woTrMark('Change'),
        description: 'Sets attributes of elements as in SVG: geometry (x, width, d, ...) and style (fill, stroke, '
            'stroke-width, opacity, font-size, ...). Style given to a group is for all that is in it',
        specs: const <WoParamSpec>[
          _elements,
          WoParamSpec('attributes', WoParamType.objects, description: 'The attributes', members: <WoParamSpec>[
            WoParamSpec('name', WoParamType.string),
            WoParamSpec('value', WoParamType.string, required: false, description: 'Left out: the attribute is taken away'),
          ]),
        ],
        run: (WoParamReader p) {
          final List<WoDrawingElement> to = elements(p);
          final Map<String, String?> style = <String, String?>{}, others = <String, String?>{};
          for (final WoParamReader a in p.optionalObjects('attributes')!) {
            final String name = a.string('name').trim();
            final String? value = a.optionalString('value');
            if (!RegExp(r'^[A-Za-z_][\w.:-]*$').hasMatch(name) || name == 'id' || name.toLowerCase().startsWith('on')) {
              throw WoCommandException('drawing.set: "$name" cannot be set');
            }
            if (value != null && RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]').hasMatch(value)) {
              throw WoCommandException('drawing.set: the value of "$name" has control characters');
            }
            (WoDrawing.isStyle(name) ? style : others)[name] = value;
          }
          if (style.isEmpty && others.isEmpty) throw const WoCommandException('drawing.set: there are no attributes');
          return change(
              WoDrawingEditGroup(<WoDrawingEdit>[
                if (others.isNotEmpty)
                  for (final WoDrawingElement e in to) WoSetAttributes(e, others),
                if (style.isNotEmpty) WoSetStyle(to, style),
              ]),
              to);
        }),
    WoDataCommand(
        id: 'drawing.set_text',
        label: woTrMark('Edit text'),
        description: 'Gives a text element other characters',
        specs: const <WoParamSpec>[
          WoParamSpec('element', WoParamType.integer, description: 'Its number'),
          WoParamSpec('text', WoParamType.string, description: r'\n begins a new line'),
        ],
        run: (WoParamReader p) {
          final WoDrawingElement e = numbers.find(p, p.integer('element'), drawing());
          if (e.kind != WoDrawingKind.text) {
            throw WoCommandException('drawing.set_text: element ${p.integer('element')} is no text');
          }
          return change(WoSetText(e, p.string('text')), <WoDrawingElement>[e]);
        }),
    WoDataCommand(
        id: 'drawing.gradient',
        label: woTrMark('Gradient'),
        description: 'Fills shapes, also those in groups, with a gradient; texts keep their colour',
        specs: <WoParamSpec>[_elements, ...const WoGradientParamCodec().specs],
        run: (WoParamReader p) {
          final List<WoDrawingElement> to = elements(p);
          return change(WoSetGradient(to, const WoGradientParamCodec().decode(p)), to);
        }),
    WoDataCommand(
        id: 'drawing.transform',
        label: woTrMark('Transform'),
        description: 'Scales and turns elements together around their middle, then moves them',
        specs: const <WoParamSpec>[
          _elements,
          WoParamSpec('x', WoParamType.number, required: false, description: 'How far to the right'),
          WoParamSpec('y', WoParamType.number, required: false, description: 'How far down'),
          WoParamSpec('scale', WoParamType.number,
              required: false, minimum: 0.001, maximum: 1000, description: 'Factor, 2 is twice as large'),
          WoParamSpec('angle', WoParamType.number, required: false, description: 'Degrees, clockwise'),
        ],
        run: (WoParamReader p) {
          final List<WoDrawingElement> to = elements(p);
          final double scale = p.optionalNumber('scale') ?? 1;
          WoDrawingRect? all;
          for (final WoDrawingElement e in to) {
            final WoDrawingRect? r = drawing().boundsOf(e);
            if (r != null) all = all?.union(r) ?? r;
          }
          if (all == null) throw const WoCommandException('drawing.transform: these elements have no place');
          final WoDrawingPoint c = all.centre;
          final WoDrawingMatrix matrix = WoDrawingMatrix.translation(
                  c.x + (p.optionalNumber('x') ?? 0), c.y + (p.optionalNumber('y') ?? 0))
              .times(WoDrawingMatrix.rotation(p.optionalNumber('angle') ?? 0))
              .times(WoDrawingMatrix.scaling(scale, scale))
              .times(WoDrawingMatrix.translation(-c.x, -c.y));
          return change(WoTransformElements(to, matrix), to);
        }),
    WoDataCommand(
        id: 'drawing.arrange',
        label: woTrMark('Arrange'),
        description: 'Order, groups and places of elements: to the front or back; group (the result has its '
            'number) and ungroup; align them with each other, or a single one with the drawing; equal gaps '
            'between three or more',
        specs: const <WoParamSpec>[
          _elements,
          WoParamSpec('action', WoParamType.string, values: <String>[
            'front', 'forward', 'backward', 'back', 'group', 'ungroup', 'align_left', 'align_centre', 'align_right', //
            'align_top', 'align_middle', 'align_bottom', 'distribute_across', 'distribute_down',
          ]),
        ],
        run: (WoParamReader p) {
          final List<WoDrawingElement> to = elements(p);
          final String action = p.string('action');
          final WoDrawingOrder? order = WoDrawingOrder.values.asNameMap()[action];
          if (order != null) return change(WoOrderElements(to, order), to);
          switch (action) {
            case 'group':
              if (to.any((WoDrawingElement e) => !identical(e.parent, to.first.parent))) {
                throw const WoCommandException('drawing.arrange: the elements are not all in the same group');
              }
              final WoGroupElements edit = WoGroupElements(to);
              return change(edit, <WoDrawingElement>[edit.group]);
            case 'ungroup':
              for (final WoDrawingElement e in to) {
                if (!drawing().canUngroup(e)) {
                  throw WoCommandException('drawing.arrange: element ${numbers.of(e)} is no group, or it is clipped or '
                      'used elsewhere');
                }
              }
              final List<WoDrawingElement> inside = <WoDrawingElement>[for (final WoDrawingElement e in to) ...e.elements];
              return change(WoUngroupElements(to), inside);
            case 'distribute_across' || 'distribute_down':
              if (to.length < 3) throw const WoCommandException('drawing.arrange: equal gaps need three elements');
              return change(WoDistributeElements(to, vertical: action == 'distribute_down'), to);
          }
          final WoDrawingAlignment alignment = WoDrawingAlignment.values.byName(action.substring('align_'.length));
          return change(WoAlignElements(to, alignment, within: to.length == 1 ? drawing().viewBox : null), to);
        }),
    WoDataCommand(
        id: 'drawing.delete',
        label: woTrMark('Delete'),
        description: 'Removes elements',
        specs: const <WoParamSpec>[_elements],
        run: (WoParamReader p) {
          final List<WoDrawingElement> gone = elements(p);
          host.history.apply(WoDeleteElements(gone));
          return <String, Object?>{'deleted': gone.length};
        }),
    WoDataCommand(
        id: 'drawing.resize',
        label: woTrMark('Size of the drawing'),
        description: 'The size of the drawing in units (pixels at 100 %); what is drawn stays as large as it is',
        specs: const <WoParamSpec>[
          WoParamSpec('width', WoParamType.number, minimum: 1, maximum: 20000),
          WoParamSpec('height', WoParamType.number, minimum: 1, maximum: 20000),
        ],
        run: (WoParamReader p) {
          host.history.apply(WoResizeDrawing(p.number('width'), p.number('height')));
          return _size(drawing());
        }),
    WoDataCommand(
        id: 'drawing.undo',
        label: woTrMark('Undo'),
        description: 'Undoes the last change of the drawing, whoever made it',
        specs: const <WoParamSpec>[],
        isEnabled: () => host.history.canUndo,
        run: (WoParamReader p) {
          host.history.undo();
          return _size(drawing());
        }),
    WoDataCommand(
        id: 'drawing.redo',
        label: woTrMark('Redo'),
        description: 'Does the change undone last again',
        specs: const <WoParamSpec>[],
        isEnabled: () => host.history.canRedo,
        run: (WoParamReader p) {
          host.history.redo();
          return _size(drawing());
        }),
  ];
}

/// The parameters of a gradient: `stops`, `kind` and `angle`.
class WoGradientParamCodec extends WoParamCodec<WoDrawingGradient> {
  /// Creates the codec.
  const WoGradientParamCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('stops', WoParamType.string,
            description: 'Two colours or more with their positions, like "#ff0000 0%, #0000ff80 100%"; the last two '
                'digits of eight are the opacity'),
        WoParamSpec('kind', WoParamType.string,
            required: false, values: <String>['linear', 'radial'], description: 'linear if left out'),
        WoParamSpec('angle', WoParamType.number,
            required: false,
            description: 'The direction of a linear one in degrees, clockwise: 0 from left to right, 90 from top to '
                'bottom. If left out a shape with a gradient keeps its direction'),
      ];

  @override
  WoDrawingGradient decode(WoParamReader reader) {
    final List<(WoColour, double)>? stops = WoDrawingGradient.parseStops(reader.string('stops'));
    final String kind = reader.optionalString('kind') ?? 'linear';
    if (stops == null) throw const WoCommandException('"stops" must be like "#ff0000 0%, #0000ff 100%"');
    if (kind != 'linear' && kind != 'radial') throw WoCommandException('"$kind" is no kind of gradient');
    return WoDrawingGradient(stops, isRadial: kind == 'radial', angle: reader.optionalNumber('angle'));
  }

  @override
  Map<String, Object?> encode(WoDrawingGradient params) => <String, Object?>{
        'stops': WoDrawingGradient.writeStops(params.stops),
        'kind': params.isRadial ? 'radial' : 'linear',
        'angle': ?params.angle,
      };
}

Iterable<WoDrawingElement> _shown(WoDrawingElement parent) => parent.elements.where(
    (WoDrawingElement e) => e.kind != WoDrawingKind.definition && e.kind != WoDrawingKind.other);

Map<String, Object?> _size(WoDrawing d) {
  final WoDrawingRect box = d.viewBox;
  final bool isPlain = box.left == 0 && box.top == 0 && box.width == d.width && box.height == d.height;
  return <String, Object?>{
    'width': _number(d.width),
    'height': _number(d.height),
    // (the coordinates of the elements are those of the viewBox)
    if (!isPlain) 'viewBox': <num>[box.left, box.top, box.width, box.height].map(_number).toList(),
  };
}

Map<String, Object?> _bounds(WoDrawing d, WoDrawingElement e) {
  final WoDrawingRect? r = d.boundsOf(e);
  return r == null
      ? const <String, Object?>{}
      : <String, Object?>{'x': _number(r.left), 'y': _number(r.top), 'width': _number(r.width), 'height': _number(r.height)};
}

num _number(num value) {
  final double rounded = (value * 100).round() / 100;
  return rounded == rounded.roundToDouble() ? rounded.round() : rounded;
}

// The numbers of the elements. They are not in the file: only what is read gets one.
class _WoNumbers {
  final Expando<int> _numbers = Expando<int>();
  int _last = 0;

  int of(WoDrawingElement e) => _numbers[e] ??= ++_last;

  WoDrawingElement find(WoParamReader p, int number, WoDrawing drawing) {
    WoDrawingElement? search(WoDrawingElement parent) {
      for (final WoDrawingElement e in parent.elements) {
        if (_numbers[e] == number) return e;
        final WoDrawingElement? inside = search(e);
        if (inside != null) return inside;
      }
      return null;
    }

    return search(drawing.root) ??
        (throw WoCommandException(
            '${p.commandId}: there is no element $number, see drawing.read', WoCommandError.notFound));
  }

  // The elements that the parameter `elements` names, each once.
  List<WoDrawingElement> read(WoParamReader p, WoDrawing drawing) {
    final List<int?> wanted = <int?>[
      for (final String s in p.string('elements').split(RegExp(r'[\s,]+')))
        if (s.isNotEmpty) int.tryParse(s),
    ];
    if (wanted.isEmpty || wanted.contains(null)) {
      throw WoCommandException('${p.commandId}: "elements" must be numbers like "3 5 8"');
    }
    return <WoDrawingElement>[for (final int? n in wanted.toSet()) find(p, n!, drawing)];
  }
}
