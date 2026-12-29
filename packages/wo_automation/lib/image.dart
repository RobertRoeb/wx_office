/// The commands of the paint program for programs (the MCP server): read an
/// image and draw on it.
///
/// | Command | Does |
/// | --- | --- |
/// | `image.info` | name, size, state |
/// | `image.picture` | the image as PNG, to look at it |
/// | `image.draw` | draws shapes, one after the other |
/// | `image.place_picture` | puts another picture into it |
/// | `image.crop` | leaves only a part |
/// | `image.undo`, `image.redo` | the history |
///
/// Coordinates are pixels from the top left corner; every call is one step for
/// Undo, or changes nothing if it fails.
///
/// ```dart
/// final WoCommandRegistry registry = WoCommandRegistry()..addAll(woImageCommands(host));
/// await registry.call('image.draw', <String, Object?>{
///   'shapes': <Object?>[
///     <String, Object?>{'kind': 'ellipse', 'x': 10, 'y': 10, 'x2': 90, 'y2': 60, 'fill': '#ffc000'},
///   ],
/// }, grant: WoGrant.edit);
/// ```
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';

import 'wo_automation.dart' show woDecodeBase64;

/// What [woImageCommands] need from the window with the image.
abstract interface class WoImageHost {
  /// The image and its history; asked for with every call.
  WoImageHistory get history;

  /// What `image.info` tells besides the size: the name, ...
  Map<String, Object?> get imageInfo;

  /// The contents of the image file that the parameters `path` and `place` of
  /// [p] name, see `WoPictureHost.readPictureFile`.
  Future<Uint8List> readPictureFile(WoParamReader p);

  /// The image in the file [bytes]; throws a [WoImageException] if it cannot be
  /// read.
  Future<WoImage> decode(Uint8List bytes);
}

const int _limit = 100000;
const WoParamSpec _x = WoParamSpec('x', WoParamType.integer, minimum: -_limit, maximum: _limit);
const WoParamSpec _y = WoParamSpec('y', WoParamType.integer, minimum: -_limit, maximum: _limit);

// The most pixels of a side.
const int _maxSide = 8000;

/// The commands on the image of [host], see the library.
List<WoCommand<Object>> woImageCommands(WoImageHost host) => <WoCommand<Object>>[
      WoDataCommand(
          id: 'image.info',
          label: 'image.info',
          access: WoAccess.read,
          description: 'Name, size in pixels and state of the image',
          specs: const <WoParamSpec>[],
          run: (WoParamReader p) => <String, Object?>{
                for (final MapEntry<String, Object?> e in host.imageInfo.entries)
                  // (the folders of the user are only for programs that work with files)
                  if (e.key != 'location' || (p.grant?.access.includes(WoAccess.files) ?? true)) e.key: e.value,
                ..._size(host),
                'transparent': host.history.image.hasTransparency,
                'modified': host.history.isModified,
              }),
      WoDataCommand(
          id: 'image.picture',
          label: 'image.picture',
          access: WoAccess.read,
          description: 'The image as a picture, to look at it and to check what was drawn',
          specs: const <WoParamSpec>[
            WoParamSpec('zoom', WoParamType.integer,
                required: false, minimum: 1, maximum: 100, description: 'Percent; if left out 100, or less for a large image'),
          ],
          run: (WoParamReader p) {
            final WoImage image = host.history.image;
            final int side = image.width > image.height ? image.width : image.height;
            final int zoom = p.optionalInteger('zoom') ?? (side > 1600 ? (160000 ~/ side).clamp(1, 100) : 100);
            final ({int width, int height}) size = image.zoomedSize(zoom);
            final WoImage shown = zoom == 100 ? image : image.resized(size.width, size.height);
            return <String, Object?>{..._size(host), 'zoom': zoom, 'png': base64Encode(shown.writePng())};
          }),
      WoDataCommand(
          id: 'image.draw',
          label: woTrMark('Draw'),
          description: 'Draws shapes on the image, one above the other in their order. Coordinates are pixels from '
              'the top left corner. line: from x, y to x2, y2. rectangle and ellipse: in the box from x, y to x2, y2. '
              'polygon (closed) and path (open): through "points". fill: the area of one colour around x, y gets '
              '"color". Rectangles, ellipses and polygons need "color" for the outline, "fill" for the inside, or both. '
              'There is no text',
          specs: const <WoParamSpec>[
            WoParamSpec('shapes', WoParamType.objects, description: 'The shapes; give many in one call', members: <WoParamSpec>[
              WoParamSpec('kind', WoParamType.string,
                  values: <String>['line', 'rectangle', 'ellipse', 'polygon', 'path', 'fill']),
              WoParamSpec('x', WoParamType.integer, required: false, minimum: -_limit, maximum: _limit),
              WoParamSpec('y', WoParamType.integer, required: false, minimum: -_limit, maximum: _limit),
              WoParamSpec('x2', WoParamType.integer, required: false, minimum: -_limit, maximum: _limit),
              WoParamSpec('y2', WoParamType.integer, required: false, minimum: -_limit, maximum: _limit),
              WoParamSpec('points', WoParamType.string, required: false, description: 'As in SVG: "10,20 40,5 70,20"'),
              WoParamSpec('color', WoParamType.string, required: false, description: 'Of lines and outlines: #RRGGBB, or transparent'),
              WoParamSpec('fill', WoParamType.string, required: false, description: 'Of the inside: #RRGGBB, or transparent'),
              WoParamSpec('width', WoParamType.integer, required: false, minimum: 1, maximum: 500, description: 'Width of lines in pixels, 1 if left out'),
              WoParamSpec('tolerance', WoParamType.integer, required: false, minimum: 0, maximum: 255, description: 'For kind fill: how much the colours may differ, 0 if left out'),
            ]),
          ],
          run: (WoParamReader p) {
            final List<WoImageEdit> edits = <WoImageEdit>[for (final WoParamReader s in p.optionalObjects('shapes')!) _shape(s)];
            if (edits.isEmpty) throw const WoCommandException('image.draw: there are no shapes');
            host.history.apply(WoEditGroup(edits));
            return <String, Object?>{'shapes': edits.length};
          }),
      WoDataCommand(
          id: 'image.place_picture',
          label: woTrMark('Picture'),
          description: 'Puts a picture (PNG, JPEG, GIF, BMP) into the image. Give one of "path" and "data". What lies '
              'outside of the image is cut off',
          specs: const <WoParamSpec>[
            _x,
            _y,
            WoParamSpec('path', WoParamType.string, required: false, description: 'Absolute path of an image file, in a folder that the user allows'),
            WoParamSpec('place', WoParamType.string, required: false, description: 'Where the path is; this computer if left out'),
            WoParamSpec('data', WoParamType.string, required: false, description: 'The image file in base64; for small pictures'),
            WoParamSpec('width', WoParamType.integer, required: false, minimum: 1, maximum: _maxSide, description: 'Width in the image in pixels; if only one of width and height is given, the other follows from it'),
            WoParamSpec('height', WoParamType.integer, required: false, minimum: 1, maximum: _maxSide),
          ],
          run: (WoParamReader p) async {
            if ((p.json['path'] == null) == (p.json['data'] == null)) {
              throw const WoCommandException('image.place_picture: give either "path" or "data"');
            }
            final Uint8List bytes = p.json['path'] == null ? woDecodeBase64(p, 'data') : await host.readPictureFile(p);
            WoImage picture;
            try {
              picture = await host.decode(bytes);
            } on WoImageException catch (e) {
              throw WoCommandException('image.place_picture: ${e.message}', WoCommandError.failed);
            }
            final int? width = p.optionalInteger('width');
            final int? height = p.optionalInteger('height');
            if (width != null || height != null) {
              final int w = width ?? (picture.width * height! / picture.height).round().clamp(1, _maxSide);
              final int h = height ?? (picture.height * width! / picture.width).round().clamp(1, _maxSide);
              if (w != picture.width || h != picture.height) picture = picture.resized(w, h);
            }
            host.history.apply(WoPlaceImage(picture, p.integer('x'), p.integer('y')));
            return <String, Object?>{'width': picture.width, 'height': picture.height};
          }),
      WoDataCommand(
          id: 'image.crop',
          label: woTrMark('Crop'),
          description: 'Leaves only a part of the image, which gets that size',
          specs: const <WoParamSpec>[
            _x,
            _y,
            WoParamSpec('width', WoParamType.integer, minimum: 1),
            WoParamSpec('height', WoParamType.integer, minimum: 1),
          ],
          run: (WoParamReader p) {
            final WoImageRect rect = WoImageRect(p.integer('x'), p.integer('y'), p.integer('width'), p.integer('height'));
            if (rect.intersect(host.history.image.bounds).isEmpty) {
              throw const WoCommandException('image.crop: nothing of the image is there');
            }
            host.history.apply(WoCropImage(rect));
            return _size(host);
          }),
      WoDataCommand(
          id: 'image.undo',
          label: woTrMark('Undo'),
          description: 'Undoes the last change of the image, whoever made it',
          specs: const <WoParamSpec>[],
          isEnabled: () => host.history.canUndo,
          run: (WoParamReader p) {
            host.history.undo();
            return _size(host);
          }),
      WoDataCommand(
          id: 'image.redo',
          label: woTrMark('Redo'),
          description: 'Does the change undone last again',
          specs: const <WoParamSpec>[],
          isEnabled: () => host.history.canRedo,
          run: (WoParamReader p) {
            host.history.redo();
            return _size(host);
          }),
    ];

Map<String, Object?> _size(WoImageHost host) =>
    <String, Object?>{'width': host.history.image.width, 'height': host.history.image.height};

WoColour? _colour(WoParamReader p, String name) {
  final String? value = p.optionalString(name)?.trim();
  if (value == null) return null;
  if (value == 'transparent') return const WoColour(0, 0, 0, alpha: 0);
  final int? rgb = RegExp(r'^#?[0-9A-Fa-f]{6}$').hasMatch(value) ? int.parse(value.replaceFirst('#', ''), radix: 16) : null;
  if (rgb == null) throw WoCommandException('${p.commandId}: "$name" must be #RRGGBB or transparent');
  return WoColour(rgb >> 16, rgb >> 8 & 255, rgb & 255);
}

List<({int x, int y})> _points(WoParamReader p, int least) {
  final List<double?> numbers = <double?>[
    for (final String s in p.string('points').split(RegExp(r'[\s,]+')))
      if (s.isNotEmpty) double.tryParse(s),
  ];
  if (numbers.length.isOdd || numbers.length < 2 * least || numbers.any((double? n) => n == null || !(n.abs() <= _limit))) {
    throw WoCommandException('${p.commandId}: "points" must be $least or more points like "10,20 40,5 70,20"');
  }
  return <({int x, int y})>[
    for (int i = 0; i < numbers.length; i += 2) (x: numbers[i]!.round(), y: numbers[i + 1]!.round()),
  ];
}

WoImageEdit _shape(WoParamReader p) {
  final String kind = p.string('kind');
  final WoColour? colour = _colour(p, 'color');
  final WoColour? fill = _colour(p, 'fill');
  final int width = p.optionalInteger('width') ?? 1;
  WoColour line() => colour ?? (throw WoCommandException('${p.commandId}: a $kind needs "color"'));
  void needsColour() {
    if (colour == null && fill == null) throw WoCommandException('${p.commandId}: a $kind needs "color", "fill" or both');
  }

  switch (kind) {
    case 'line':
      return WoDrawLine(p.integer('x'), p.integer('y'), p.integer('x2'), p.integer('y2'), colour: line(), width: width);
    case 'path':
      return WoDrawPath(_points(p, 1), colour: line(), width: width);
    case 'fill':
      return WoFloodFill(p.integer('x'), p.integer('y'), colour: line(), tolerance: p.optionalInteger('tolerance') ?? 0);
    case 'polygon':
      needsColour();
      return WoDrawPolygon(_points(p, 3), colour: colour, width: width, fill: fill);
    case 'ellipse':
      needsColour();
      return WoDrawEllipse(p.integer('x'), p.integer('y'), p.integer('x2'), p.integer('y2'),
          colour: colour, width: width, fill: fill);
    default:
      needsColour();
      return WoDrawRectangle(p.integer('x'), p.integer('y'), p.integer('x2'), p.integer('y2'),
          colour: colour, width: width, fill: fill);
  }
}
