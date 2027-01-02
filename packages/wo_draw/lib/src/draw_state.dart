// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The tool and the style with which the user draws.

import 'package:wo_drawing/wo_drawing.dart';

/// What the mouse does in the view.
enum WoDrawTool {
  /// Selects, moves, resizes and turns.
  select,

  /// Draws a straight line, a rectangle, an ellipse.
  line,
  rectangle,
  ellipse,

  /// A path of lines and curves, point by point.
  path,

  /// A line by hand.
  pencil,

  /// Writes a text where the user clicks.
  text,
}

/// The line widths offered.
const List<double> woDrawWidths = <double>[0.5, 1, 1.5, 2, 3, 4, 6, 8, 12, 20];

/// The zoom steps offered, in percent.
const List<int> woDrawZoomSteps = <int>[10, 25, 50, 75, 100, 150, 200, 300, 400, 800, 1600];

/// The kinds of dashes: names, with the lengths of dashes and gaps as multiples of
/// the line width.
const Map<String, List<double>> woDrawDashes = <String, List<double>>{
  'solid': <double>[],
  'dashed': <double>[4, 2],
  'dotted': <double>[1, 1],
  'dash_dot': <double>[4, 2, 1, 2],
};

/// The settings of a drawing window: what is drawn next has them. They follow what is selected,
/// except for [fill], which only shows it.
class WoDrawState {
  /// The current tool.
  WoDrawTool tool = WoDrawTool.select;

  /// The colour for nothing.
  static const String none = 'none';

  /// Whether the user works with a text: it has a colour of its own.
  bool isText = false;
  String _shapeFill = '#9dc3e6';
  String _textFill = '#000000';

  // that of what is selected; what is drawn next does not take it over: an open path has none
  String? _selectedFill;

  /// The inside, `#rrggbb` or [none]: of what is selected, otherwise of texts if [isText], or of
  /// shapes.
  String get fill => _selectedFill ?? (isText ? _textFill : _shapeFill);
  set fill(String colour) {
    if (_selectedFill != null) _selectedFill = colour;
    isText ? _textFill = colour : _shapeFill = colour;
  }

  /// The line, `#rrggbb` or [none].
  String stroke = '#1f4e79';

  /// The width of lines in units of the drawing, and their dashes (a key of [woDrawDashes]).
  double lineWidth = 1.5;
  String dashes = 'solid';

  /// The opacity of what is selected, in percent.
  int opacity = 100;

  /// The font of texts; the size in units of the drawing.
  String fontName = 'Arial';
  double fontSize = 24;
  bool bold = false;
  bool italic = false;

  /// The zoom in percent.
  int zoom = 100;

  /// The attributes of a new shape.
  Map<String, String> shapeStyle({bool isFilled = true}) => <String, String>{
        'fill': isFilled ? _shapeFill : none,
        // (a line without a colour would not be seen)
        'stroke': !isFilled && stroke == none ? '#000000' : stroke,
        'stroke-width': woSvgNumber(lineWidth),
        if (dashes != 'solid') 'stroke-dasharray': woDashesFor(dashes, lineWidth)!,
        'stroke-linejoin': 'round',
        if (!isFilled && dashes == 'solid') 'stroke-linecap': 'round',
      };

  /// The attributes of a new text.
  Map<String, String> get textStyle => <String, String>{
        'fill': _textFill == none ? '#000000' : _textFill,
        'font-family': fontName,
        if (bold) 'font-weight': 'bold',
        if (italic) 'font-style': 'italic',
      };

  /// Nothing is selected any more.
  void followNothing() {
    _selectedFill = null;
    opacity = 100;
    isText = tool == WoDrawTool.text;
  }

  /// Takes the style of [item], which is selected. A gradient changes nothing here.
  void follow(WoDrawingItem item) {
    final WoDrawingStyle style = item.style;
    String colour(WoDrawingPaint paint, String otherwise) => switch (paint) {
          WoColourPaint(colour: final WoColour c) => woCssColour(c),
          WoNoPaint() => none,
          _ => otherwise,
        };
    isText = item.runs.isNotEmpty;
    _selectedFill = colour(style.fill, isText ? _textFill : _shapeFill);
    if (isText) {
      fontName = woFontFamilies(style.fontFamily).firstOrNull ?? fontName;
      fontSize = style.fontSize;
      bold = style.isBold;
      italic = style.isItalic;
      return;
    }
    stroke = colour(style.stroke, stroke);
    if (!style.isStroked) return;
    lineWidth = style.strokeWidth;
    dashes = woDashKind(style);
  }
}

/// The value of `stroke-dasharray` for the [kind] (a key of [woDrawDashes]) of a line of [width]; null
/// for a solid one.
String? woDashesFor(String kind, double width) {
  final List<double> lengths = woDrawDashes[kind] ?? const <double>[];
  return lengths.isEmpty ? null : lengths.map((double l) => woSvgNumber(l * width)).join(' ');
}

/// The kind of dashes that [style] has, the nearest one for others.
String woDashKind(WoDrawingStyle style) => style.dashes.isEmpty
    ? 'solid'
    : style.dashes.length > 2
        ? 'dash_dot'
        : style.dashes.first > 2 * style.strokeWidth
            ? 'dashed'
            : 'dotted';

/// The names in the value of `font-family`, without quotes.
List<String> woFontFamilies(String value) => <String>[
      for (final String name in value.split(','))
        if (name.replaceAll(RegExp('["\']'), '').trim() case final String n when n.isNotEmpty) n,
    ];
