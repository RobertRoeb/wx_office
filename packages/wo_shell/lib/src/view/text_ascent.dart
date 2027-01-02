// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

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
/// A `WxGraphicsContext` draws text with its ascent below the top, in all ports.
/// The extent of a `WxDC` differs in wxDart Native: on macOS the height includes
/// the external leading, on Windows it does not. wxDart Web and wxDart Flutter
/// give no leading.
double woTextAscent(WxTextExtent extent) {
  final int ascent = extent.height - extent.descent;
  final bool isWithout = wxUsesNative() && wxIsMSW();
  return (isWithout ? ascent : ascent - extent.externalLeading).toDouble();
}
