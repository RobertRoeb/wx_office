// The tool, colour and width with which the user draws.

import 'package:wo_image/wo_image.dart';

/// What a drag with the mouse draws.
enum WoPaintTool {
  /// Nothing: selects a part of the image, or moves the selected one.
  select,

  /// A straight line from where the mouse was pressed to where it was
  /// released.
  line,

  /// The outline of a rectangle.
  rectangle,

  /// A rectangle filled with the colour.
  filledRectangle,
}

/// The line widths offered, in pixels.
const List<int> woPaintWidths = <int>[1, 2, 3, 5, 8, 12];

/// The settings of a paint window that the next drawing uses.
class WoPaintState {
  /// The current tool.
  WoPaintTool tool = WoPaintTool.line;

  /// The colour, as `#rrggbb`.
  String colour = '#000000';

  /// The width of lines and outlines in pixels.
  int width = 2;

  /// [colour] as a [WoColour].
  WoColour get woColour => woColourFromHex(colour);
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
