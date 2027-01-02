// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

/// The paint program of wxoffice: a window with a ribbon in which an image
/// is drawn with lines and rectangles, and saved and opened as PNG. The
/// image itself is the model of `wo_image`.
///
/// ```dart
/// WxPaintFrame(width: 800, height: 600).show();
/// ```
///
/// | Part | Contents |
/// | --- | --- |
/// | [WxPaintFrame] | the window: ribbon, backstage (New, Open, Save, Close), view, status line |
/// | [WxPaintView] | shows the image and draws on it with the mouse |
/// | [woCreatePaintCommands] | the commands of the window (`file.*`, `edit.undo`, `paint.*`, `filter.*`) |
/// | [woImageFileCommands] | the commands for programs that write files (`image.save_to`) |
/// | [woFilterKinds], [WxFilterPanel] | the filters with settings, and the panel in which they are set |
/// | [WoPaintState] | the current tool, colour and line width |
library;

export 'src/filters.dart';
export 'src/paint_commands.dart';
export 'src/paint_frame.dart';
export 'src/paint_state.dart';
export 'src/paint_view.dart';
export 'src/program_commands.dart';
