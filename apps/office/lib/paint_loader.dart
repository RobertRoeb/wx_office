// Access to the paint program for main.dart. In wxDart Web it is a deferred
// library, loaded when the first image is made, so that the word processor
// starts as fast as before; elsewhere it is part of the program (wxDart
// Native never completes loadLibrary(), see docs/ROADMAP.md, M6).

export 'paint_loader_direct.dart' if (dart.library.js_interop) 'paint_loader_deferred.dart';
