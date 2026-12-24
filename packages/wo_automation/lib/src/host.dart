// Where the commands find the document.

part of '../wo_automation.dart';

/// What the commands need from the program that shows (or only holds) the
/// document.
abstract interface class WoAutomationHost {
  /// The history of the document; all edits go through it. It is asked for with
  /// every call, as a window may show another document.
  WoHistory get history;

  /// What `doc.info` tells besides the content: the name, the place, …
  Map<String, Object?> get documentInfo;

  /// Who writes the comments of these commands.
  WoCommentAuthor get author;

  /// Runs [change], which changes the document, and then shows the document as
  /// it is; the selection of the user should stay on its text.
  void edit(void Function() change);
}

/// A host without a window: a document and its history.
class WoHistoryHost implements WoAutomationHost {
  /// Creates the host for the document of [history].
  WoHistoryHost(this.history, {this.author = (name: 'wxoffice', initials: 'wx')});

  @override
  final WoHistory history;

  @override
  final WoCommentAuthor author;

  @override
  Map<String, Object?> get documentInfo => const <String, Object?>{};

  @override
  void edit(void Function() change) => change();
}

/// A host with a window, where the user has a selection.
abstract interface class WoSelectionHost implements WoAutomationHost {
  /// The selection of the user, or the caret (both ends the same); null while
  /// there is none.
  WoTextSelection? get selection;

  /// Selects text and shows it.
  void select(WoTextSelection selection);
}

/// All commands on the document of [host]: `doc.…`, those that read it and
/// those that change it; for a [WoSelectionHost] also `doc.selection` and
/// `doc.select`.
List<WoCommand<Object>> woDocumentCommands(WoAutomationHost host) =>
    <WoCommand<Object>>[..._ReadCommands(host).create(), ..._EditCommands(host).create(), if (host is WoSelectionHost) ..._SelectionCommands(host).create()];
