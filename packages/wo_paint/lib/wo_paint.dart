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
/// | [woCreatePaintCommands] | the commands of the window (`file.*`, `edit.undo`, `paint.*`) |
/// | [woImageFileCommands] | the commands for programs that write files (`image.save_to`) |
/// | [WoPaintState] | the current tool, colour and line width |
library;

export 'src/paint_commands.dart';
export 'src/paint_frame.dart';
export 'src/paint_state.dart';
export 'src/paint_view.dart';
export 'src/program_commands.dart';
