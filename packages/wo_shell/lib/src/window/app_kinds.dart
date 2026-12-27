// The programs of wxoffice as the shell sees them, and the windows that show
// a document.

import 'dart:async';

import 'package:wx_dart/wx_dart.dart';

import 'recovery.dart';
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
    this.openRecovered,
    this.newPage,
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

  /// As [openFile] for a document recovered after a crash; null if the program
  /// makes no backups.
  final Future<void> Function(WoRecovered document)? openRecovered;

  /// wxDart Web: the page that starts with a new document in a browser tab
  /// of its own, see [newTabPage]. Null for the query `app=<id>` alone.
  final Uri Function()? newPage;

  /// The page of a browser tab with a new document (wxDart Web).
  Uri newTabPage() =>
      newPage?.call() ?? Uri.base.replace(queryParameters: <String, String>{'app': id});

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

/// A page that the app adds to the start page, for what concerns all programs
/// (settings, AI agents). It has an entry of its own in the sidebar.
///
/// ```dart
/// woStartPages.add(WoStartPage(
///     title: woTrMark('AI agents'), icon: 'file.agents', build: WxAgentsPage.new));
/// ```
class WoStartPage {
  /// Creates the description; [title] is English, marked with `woTrMark`.
  const WoStartPage({required this.title, required this.icon, required this.build, this.onChosen});

  /// The name in the sidebar, and its icon in `art/`.
  final String title;
  final String icon;

  /// Makes the window with the page. This happens when wxoffice starts, so
  /// what takes long belongs into [onChosen].
  final WxWindow Function(WxWindow parent) build;

  /// Called with the page every time the user has chosen it.
  final void Function(WxWindow page)? onChosen;
}

/// The pages added to the start page, in their order.
final List<WoStartPage> woStartPages = <WoStartPage>[];

// ---- Document windows ----

// The windows showing a document.
final List<WxTopLevelWindow> _documentWindows = <WxTopLevelWindow>[];

/// Set when the session ends (Quit, the browser tab is left): the start
/// page does not come back then.
bool woSessionEnding = false;

/// Set when the user asked to quit while documents had unsaved changes:
/// the quit was vetoed and their windows ask whether to save. When the
/// last of them has gone, the application ends (instead of showing the
/// start page); [woQuitCancelled] clears it.
bool woQuitPending = false;

/// The user cancelled the question whether to save (or saving failed)
/// during a quit: the application goes on.
void woQuitCancelled() => woQuitPending = false;

/// Whether a window shows a document.
bool get woHasDocumentWindows => _documentWindows.isNotEmpty;

/// Asks all windows showing a document to close (as their close buttons
/// do: those with changes ask whether to save).
void woCloseDocumentWindows() {
  for (final WxTopLevelWindow window in List<WxTopLevelWindow>.of(_documentWindows)) {
    window.close();
  }
}

/// A window showing a document is asked to close: call this first. True if
/// that is part of a Quit; then the window must stay for now: all windows
/// are asked again at once.
///
/// wxDart Native on macOS quits by closing all windows one after the other,
/// the start page first. That is not to be told from its close button until
/// the next window is asked, too, before anything else happens.
bool woIsQuitting() {
  if (!WxStartFrame.wasJustClosed) return false;
  if (!woQuitPending) {
    woQuitPending = true;
    Timer.run(woCloseDocumentWindows);
  }
  return true;
}

/// A window showing a document has been created.
void woDocumentWindowOpened(WxTopLevelWindow window) => _documentWindows.add(window);

/// A window showing a document is about to be destroyed: call this before
/// destroying it. When it was the last one, the start page is shown
/// again (in wxDart Native before the window goes, so that the application
/// does not end).
void woDocumentWindowClosed(WxTopLevelWindow window) {
  _documentWindows.remove(window);
  if (_documentWindows.isNotEmpty || woSessionEnding) return;
  if (woQuitPending) {
    // the quit goes on: the last window
    woSessionEnding = true;
    WxStartFrame.closeStart();
    return;
  }
  WxStartFrame.showStart();
}
