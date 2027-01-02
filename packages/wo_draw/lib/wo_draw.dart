// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

/// The drawing program of wxoffice: a window with a ribbon in which a drawing of shapes and texts
/// is made and changed, and saved and opened as SVG. The drawing itself is the model of
/// `wo_drawing`.
///
/// ```dart
/// WxDrawFrame(width: 800, height: 600).show();
/// ```
///
/// | Part | Contents |
/// | --- | --- |
/// | [WxDrawFrame] | the window: ribbon, backstage (New, Open, Save, Close), view, status line |
/// | [WxDrawView] | shows the drawing and changes it with the mouse: select, move, resize, turn, draw |
/// | [WxDrawingPainter] | draws a `WoDrawing` with a graphics context of wxDart |
/// | [woExportDrawingPdf] | writes a `WoDrawing` as PDF |
/// | [WxGradientDialog] | lets the user choose a gradient |
/// | [woDrawingFileCommands] | the commands on files for programs |
/// | [woCreateDrawCommands] | the commands of the window (`file.*`, `edit.*`, `draw.*`, `view.*`) |
/// | [WoDrawState] | the current tool, colours, line and font |
library;

export 'src/draw_commands.dart';
export 'src/draw_dialogs.dart';
export 'src/draw_frame.dart';
export 'src/draw_state.dart';
export 'src/draw_view.dart';
export 'src/drawing_painter.dart';
export 'src/gradient_dialog.dart';
export 'src/pdf_export.dart';
export 'src/program_commands.dart';
