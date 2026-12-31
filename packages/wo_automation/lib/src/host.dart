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
  WoHistoryHost(this.history, {this.author = (name: 'WxOffice', initials: 'wx')});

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

/// A host that finds the pictures for `doc.insert_picture`; without it only
/// pictures in the parameters (`data`) can be inserted.
abstract interface class WoPictureHost implements WoAutomationHost {
  /// The contents of the image file that the parameters `path` and `place` of
  /// [p] name. Throws a [WoCommandException] if the program may not read it or
  /// it is not there.
  Future<Uint8List> readPictureFile(WoParamReader p);

  /// Reads the image or SVG drawing in [bytes], a drawing with an image of it
  /// ([WoImageData.withSvg]); null if they are neither or cannot be drawn.
  Future<WoImageData?> decodePicture(Uint8List bytes);

  /// The image that the window [number] of the paint program shows now, as a
  /// PNG file. Throws a [WoCommandException] if there is no such window or
  /// agents may not work in it.
  Uint8List pictureOfWindow(int number);
}

/// The bytes that the parameter [name] of [p] holds in base64, also as a
/// `data:` address. Throws a [WoCommandException] if it is something else.
Uint8List woDecodeBase64(WoParamReader p, String name) {
  String text = p.string(name).replaceAll(RegExp(r'\s'), '');
  if (text.startsWith('data:')) text = text.substring(text.indexOf(',') + 1);
  try {
    return base64.decode(base64.normalize(text));
  } on FormatException {
    throw WoCommandException('${p.commandId}: "$name" is not base64');
  }
}

/// All commands on the document of [host]: `doc.…`, those that read it and
/// those that change it; for a [WoSelectionHost] also `doc.selection` and
/// `doc.select`.
List<WoCommand<Object>> woDocumentCommands(WoAutomationHost host) =>
    <WoCommand<Object>>[..._ReadCommands(host).create(), ..._EditCommands(host).create(), if (host is WoSelectionHost) ..._SelectionCommands(host).create()];
