// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The tool, colour and width with which the user draws.

import 'package:wo_image/wo_image.dart';

/// What a drag with the mouse draws.
enum WoPaintTool {
  /// Nothing: selects a part of the image, or moves the selected one.
  select,

  /// The same with a shape drawn by hand.
  lasso,

  /// The same with a click: the area around it that has nearly the same colour.
  wand,

  /// A line along the way of the mouse.
  pencil,

  /// The same in the background colour, which may be transparent.
  eraser,

  /// A straight line from where the mouse was pressed to where it was
  /// released.
  line,

  /// The outline of a rectangle.
  rectangle,

  /// A rectangle filled with the colour.
  filledRectangle,
}

/// The line widths offered, in pixels.
const List<int> woPaintWidths = <int>[1, 2, 3, 5, 8, 12, 16, 24, 32, 48];

/// The tolerances offered for [WoPaintTool.wand].
const List<int> woPaintTolerances = <int>[0, 8, 16, 32, 48, 64, 96, 128];

/// The settings of a paint window that the next drawing uses.
class WoPaintState {
  /// The current tool.
  WoPaintTool tool = WoPaintTool.pencil;

  /// The colour, as `#rrggbb`.
  String colour = '#000000';

  /// What the eraser paints, and what is left where something was taken away:
  /// `#rrggbb` or [transparent].
  String background = '#ffffff';

  /// The [background] that lets shine through what is below the image.
  static const String transparent = 'transparent';

  /// The width of lines and outlines in pixels, and that of the eraser.
  int lineWidth = 2;
  int eraserWidth = 16;

  /// Whether the tool selects, and moves what is selected.
  bool get isSelecting => tool == WoPaintTool.select || tool == WoPaintTool.lasso || tool == WoPaintTool.wand;

  /// How much red, green, blue and alpha may differ from the pixel clicked with
  /// [WoPaintTool.wand], 0 to 255.
  int tolerance = 32;

  /// The width for the current tool.
  int get width => tool == WoPaintTool.eraser ? eraserWidth : lineWidth;
  set width(int pixels) => tool == WoPaintTool.eraser ? eraserWidth = pixels : lineWidth = pixels;

  /// [colour] as a [WoColour].
  WoColour get woColour => woColourFromHex(colour);

  /// [background] as a [WoColour].
  WoColour get woBackground =>
      background == transparent ? const WoColour(0, 0, 0, alpha: 0) : woColourFromHex(background);

  /// The colour that the current tool paints.
  WoColour get toolColour => tool == WoPaintTool.eraser ? woBackground : woColour;
}

/// Converts `#rrggbb` to a colour; black if [hex] is not of that form.
WoColour woColourFromHex(String hex) {
  final RegExpMatch? match = RegExp(r'^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$').firstMatch(hex);
  if (match == null) {
    return WoColour.black;
  }
  int part(int group) => int.parse(match.group(group)!, radix: 16);
  return WoColour(part(1), part(2), part(3));
}
