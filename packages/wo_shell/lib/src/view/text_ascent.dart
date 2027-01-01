// Where the baseline is in text drawn with a graphics context.

import 'package:wx_dart/wx_dart.dart';

/// The distance in pixels from the top given to `WxGraphicsContext.drawText`
/// to the baseline of the text, from the [extent] of a text in the same font
/// (`getTextExtentEx` of a `WxDC`).
///
/// ```dart
/// dc.setFont(font);
/// final double ascent = woTextAscent(dc.getTextExtentEx('Hg'));
/// gc.drawText(text, x, baseline - ascent);
/// ```
///
/// The external leading differs in wxDart Native: on macOS the height includes
/// it, but text is drawn with its ascent below the top. On Windows the height is
/// without it, but DirectWrite draws the text below it. wxDart Web and wxDart
/// Flutter give 0.
double woTextAscent(WxTextExtent extent) {
  final int ascent = extent.height - extent.descent;
  final bool isAbove = wxUsesNative() && wxIsMSW();
  return (isAbove ? ascent + extent.externalLeading : ascent - extent.externalLeading).toDouble();
}
