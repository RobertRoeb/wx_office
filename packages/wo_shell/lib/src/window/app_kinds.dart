// The programs of wxoffice as the shell sees them, and the windows that show
// a document.

import 'package:wx_dart/wx_dart.dart';

import 'start_frame.dart';

/// A program of wxoffice (the word processor, the paint program) as the
/// start page and the other programs see it. The app registers them in
/// [woAppKinds], so that the programs need not know each other.
///
/// ```dart
/// woAppKinds.add(WoAppKind(
///     id: 'paint',
///     title: woTrMark('Paint'),
///     subtitle: woTrMark('A new image'),
///     icon: 'paint.image',
///     fileTypes: woTrMark('PNG images'),
///     extensions: const <String>['png'],
///     newDocument: () async => WxPaintFrame().show(),
///     openFile: WxPaintFrame.openFile));
/// ```
class WoAppKind {
  /// Creates the description; [title], [subtitle] and [fileTypes] are
  /// English, marked with `woTrMark`.
  const WoAppKind({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.fileTypes,
    required this.extensions,
    required this.newDocument,
    required this.openFile,
  });

  /// The name of the program, e.g. `paint`; in wxDart Web also the query
  /// `app=paint` of a browser tab that starts with it.
  final String id;

  /// The name shown and the line below it ("A new image").
  final String title;
  final String subtitle;

  /// The name of the icon in `art/` (32 × 32).
  final String icon;

  /// What its files are called ("PNG images") and their extensions
  /// without the dot.
  final String fileTypes;
  final List<String> extensions;

  /// Shows a window with a new document; completes when it is shown (in
  /// wxDart Web the program may have to be loaded first).
  final Future<void> Function() newDocument;

  /// Reads [file] and shows it in a window; completes when it is shown,
  /// with an error if the file could not be read.
  final Future<void> Function(WxFileStoreFile file) openFile;

  /// Whether the program opens files named like [fileName].
  bool opens(String fileName) {
    final String name = fileName.toLowerCase();
    return extensions.any((String extension) => name.endsWith('.$extension'));
  }
}

/// The programs, in the order the start page shows them.
final List<WoAppKind> woAppKinds = <WoAppKind>[];

/// The program with [id], or null.
WoAppKind? woAppKind(String id) {
  for (final WoAppKind kind in woAppKinds) {
    if (kind.id == id) {
      return kind;
    }
  }
  return null;
}

// ---- Document windows ----

int _documentWindows = 0;

/// Set when the session ends (Quit, the browser tab is left): the start
/// page does not come back then.
bool woSessionEnding = false;

/// Whether a window shows a document.
bool get woHasDocumentWindows => _documentWindows > 0;

/// A window showing a document has been created.
void woDocumentWindowOpened() => _documentWindows++;

/// A window showing a document is about to be destroyed: call this before
/// destroying it. When it was the last one, the start page is shown
/// again (in wxDart Native before the window goes, so that the application
/// does not end).
void woDocumentWindowClosed() {
  _documentWindows--;
  if (_documentWindows <= 0 && !woSessionEnding) {
    _documentWindows = 0;
    WxStartFrame.showStart();
  }
}
