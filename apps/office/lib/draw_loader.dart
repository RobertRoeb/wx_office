// Access to the drawing program for main.dart. In wxDart Web it is a deferred
// library, loaded when the first drawing is made,
// as the paint program; elsewhere it is part of the program (wxDart
// Native never completes loadLibrary(), see docs/ROADMAP.md, M6).

export 'draw_loader_direct.dart' if (dart.library.js_interop) 'draw_loader_deferred.dart';
