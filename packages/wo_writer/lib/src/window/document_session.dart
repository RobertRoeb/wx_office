// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The document shown in a main window.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// Counts of a document, shown in the status bar and the document
/// information.
typedef WoDocumentStatistics = ({int paragraphs, int words, int characters});

/// One open document: its model and the file it was read from or last
/// saved to. A main window shows one session at a time and may replace it
/// by another (see `WoWindowModel`), so nothing that belongs to the
/// document is kept in the window itself: commands reach the document
/// through the window's current session.
class WoDocumentSession {
  /// A new, empty document ("Document 2", ...), not saved yet.
  WoDocumentSession.newEmpty() : this._(_nextNumber++, WoDocument.blank(), null);

  /// A document read from [file].
  WoDocumentSession.opened(WoDocument document, WxFileStoreFile file) : this._(null, document, file);

  /// A document recovered from a backup: not saved, under the new name
  /// [recoveredName].
  WoDocumentSession.recovered(WoDocument document, String recoveredName)
      : this._(null, document, null, recoveredName: recoveredName);

  WoDocumentSession._(this.number, this.document, this.file, {this.recoveredName}) : history = WoHistory(document) {
    history.followUp = (WoTextPoint caret) => woFitTextBox(document, caret);
    // (no state of the history is saved)
    if (recoveredName != null) history.markSaved(-1);
  }

  /// The name of a recovered document until it is saved, else null.
  final String? recoveredName;

  /// The backup of the changes that are not saved.
  late final WoBackup backup =
      WoBackup(kind: 'writer', name: () => name, save: document.save, isModified: () => isModified);

  /// The number of a new document, in its name; null for an opened one.
  final int? number;

  /// The document model.
  final WoDocument document;

  /// The undo history; every edit of the document goes through it.
  final WoHistory history;

  /// The file the document was read from or last saved to; null for a new
  /// document that was not saved yet. Writing to it is Save (in wxDart Web
  /// a download, see `WxFileDialog.getStoreFile`).
  WxFileStoreFile? file;

  /// The name shown in the title and the document information: the file
  /// name, or "Document 1" for a new document.
  String get name =>
      file?.name ?? recoveredName ?? woTr('Document {number}', args: <String, String>{'number': '$number'});

  /// The name proposed when the document is saved under a new name.
  String get fileName {
    final WxFileStoreFile? current = file;
    if (current != null) return current.name;
    return name.toLowerCase().endsWith('.docx') ? name : '$name.docx';
  }

  /// Where the file is, for the document information; null if not saved.
  String? get location {
    final WxFileStoreFile? current = file;
    if (current == null) {
      return null;
    }
    return '${current.store.getName()}${current.path}';
  }

  /// Whether the document has changes that are not saved: false again
  /// when they are undone.
  bool get isModified => history.isModified;

  /// Whether this is a new document that was neither saved nor changed:
  /// an opened document may take its place in the window.
  bool get isUntouchedNew => file == null && !isModified;

  /// Paragraphs, words and characters of the body (characters with spaces,
  /// without paragraph ends; an object counts as one character).
  WoDocumentStatistics get statistics {
    int paragraphs = 0;
    int words = 0;
    int characters = 0;
    for (final WoParagraph paragraph in document.paragraphs) {
      final String text = paragraph.text.replaceAll('\f', ' ').replaceAll('\x0E', ' '); // page and column breaks
      if (text.trim().isNotEmpty) {
        paragraphs++;
      }
      characters += text.runes.length;
      // pictures and note marks are no words
      words += text.replaceAll(woObjectCharacter, ' ').split(_space).where((String word) => word.isNotEmpty).length;
    }
    return (paragraphs: paragraphs, words: words, characters: characters);
  }

  static final RegExp _space = RegExp(r'[\s\u00a0\u2000-\u200b\u3000\f]+');

  /// Takes the number for a document opened elsewhere (a new browser tab
  /// in wxDart Web), so that this instance does not use it again.
  static int takeNumber() => _nextNumber++;

  static int _nextNumber = _firstNumber();

  /// The number of the first new document of this instance. In wxDart Web
  /// every document can have a browser tab of its own; the tab that opens a
  /// new one passes the next number in the query `doc`, so that the tabs
  /// are not all "Document 1".
  static int _firstNumber() {
    if (!wxIsWeb()) {
      return 1;
    }
    final int? number = int.tryParse(Uri.base.queryParameters['doc'] ?? '');
    return (number != null && number > 0) ? number : 1;
  }
}
