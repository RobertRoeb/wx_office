// Editing an image that is in a document of another program: what the program
// with the document and the paint program know of each other.

import 'dart:typed_data';

/// An image in a document, given to [woEditImage].
abstract interface class WoEmbeddedImage {
  /// What is edited, for the title of the window ("Picture in letter.docx").
  String get name;

  /// The image file as it is in the document: PNG, JPEG, GIF or BMP.
  Uint8List get bytes;

  /// How the document shows it: mirrored first, then turned clockwise by
  /// [quarterTurns] × 90°. It is edited as it is shown; [replace] gets it as
  /// it was.
  ({int quarterTurns, bool flipHorizontal, bool flipVertical}) get shown;

  /// Puts [file] (PNG or JPEG) into the document in place of the image.
  /// Throws a [WoImageGoneException] if the picture is not there any more.
  void replace(Uint8List file);

  /// The window in which it was edited has gone.
  void editorClosed();
}

/// The picture whose image was edited is not in the document any more, or the
/// document was closed.
class WoImageGoneException implements Exception {
  /// Creates the exception.
  const WoImageGoneException();

  @override
  String toString() => 'the picture is not in the document any more';
}

/// The window in which a [WoEmbeddedImage] is edited.
abstract interface class WoImageEditor {
  /// Brings the window to the front.
  void showEditor();

  /// Closes the window, asking whether to save changes, then calls [then];
  /// not if the user cancels.
  void finish(void Function() then);
}

/// Opens an image of a document in the paint program; set by the app, null if
/// it has none. Completes with an error if the image cannot be read.
Future<WoImageEditor> Function(WoEmbeddedImage image)? woEditImage;
