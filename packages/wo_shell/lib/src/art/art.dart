// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Bitmaps from the SVG icons in art/ of the repository (see art/README.md).

import 'package:wx_dart/wx_dart.dart';

import 'app_icon.g.dart';
import 'icons.g.dart';

/// The colour that marks the colour bar of colour buttons in the SVG files.
const String _colourBarMarker = '#ff00ff';

String _hex(WxColour colour) {
  String two(int v) => v.toRadixString(16).padLeft(2, '0');
  return '#${two(colour.getRed())}${two(colour.getGreen())}${two(colour.getBlue())}';
}

/// The colour of the lines of the icons for the current appearance (light
/// or dark), in CSS syntax. Icons made earlier keep their colour: when this
/// changes, they have to be made again (see `WxMainRibbon.addIconMaker`).
String wxArtForeground() => _hex(wxGetSystemSettings()
    .selectLightDark(WxColour(0x40, 0x40, 0x40), WxColour(0xd8, 0xd8, 0xd8)));

// The colour of the lines of a disabled icon: between the foreground and
// the background.
String _disabledForeground() => _hex(wxGetSystemSettings()
    .selectLightDark(WxColour(0xb4, 0xb4, 0xb4), WxColour(0x6c, 0x6c, 0x6c)));

WxBitmapBundle? _appIcon;

/// Gives [window] the icon of the program for its title bar and the task bar
/// (wxDart Native on Windows and Linux; macOS takes that of the application,
/// a browser that of the page).
void woSetAppIcon(WxTopLevelWindow window) {
  if (!wxUsesNative()) return;
  window.setIcons(_appIcon ??= WxBitmapBundle.fromSVG(woAppIconSvg, const WxSize(64, 64)));
}

/// Whether [name] is an icon of `art/`.
bool wxHasArt(String name) => woIcons.containsKey(name);

/// Returns the icon [name] (e.g. `font.bold`) as a bitmap of [size] DIPs.
///
/// The lines get the foreground colour of the current appearance (light or
/// dark); [colour] (CSS syntax, e.g. `#c00000`) replaces the colour bar of
/// colour buttons. An unknown name gives an empty frame, so that a missing
/// icon is visible but does not stop the program.
///
/// With [disabled] the icon is drawn for a disabled control: its lines
/// lighter (darker in dark mode) and its colours grey. (The greyed copy of
/// `WxBitmapBundle.makeDisabled` alone, which only takes away the colours as
/// in wxWidgets, hardly differs from the grey lines of these icons.)
WxBitmapBundle wxArtBitmap(String name, int size, {String? colour, bool disabled = false}) {
  final ({int grid, String body})? icon = woIcons[name];
  final int grid = icon?.grid ?? 16;
  final String foreground = disabled ? _disabledForeground() : wxArtForeground();
  String body = icon?.body ?? '<path d="M1.5 1.5h${grid - 3}v${grid - 3}h-${grid - 3}z" stroke="#c0392b"/>';
  body = body.replaceAll('currentColor', foreground).replaceAll(_colourBarMarker, colour ?? '#c00000');
  final String svg = '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$size" '
      'viewBox="0 0 $grid $grid"><g fill="none" stroke="$foreground" stroke-width="1">$body</g></svg>';
  final WxBitmapBundle bitmap = WxBitmapBundle.fromSVG(svg, WxSize(size, size));
  return disabled ? bitmap.makeDisabled() : bitmap;
}
