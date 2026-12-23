// Access to the HTML parser. In browsers it is a deferred library, loaded
// when HTML is read for the first time, so that a program starts as fast as
// without it; elsewhere it is part of the program (loadLibrary() never
// completes in wxDart Native).

export 'html_loader_direct.dart' if (dart.library.js_interop) 'html_loader_deferred.dart';
