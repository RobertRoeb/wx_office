// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Editing an image or a drawing that is in a document of another program: what the program
// with the document and the paint or drawing program know of each other.

import 'dart:async';
import 'dart:typed_data';

/// An image in a document, given to [woEditImage], or a drawing, given to [woEditDrawing].
abstract interface class WoEmbeddedImage {
  /// What is edited, for the title of the window ("Picture in letter.docx").
  String get name;

  /// The image file as it is in the document: PNG, JPEG, GIF or BMP; for [woEditDrawing] SVG.
  Uint8List get bytes;

  /// How the document shows it: mirrored first, then turned clockwise by
  /// [quarterTurns] × 90°. It is edited as it is shown; [replace] gets it as
  /// it was. A drawing is always edited as it was.
  ({int quarterTurns, bool flipHorizontal, bool flipVertical}) get shown;

  /// Puts [file] (PNG or JPEG; SVG for a drawing) into the document in place of the image; a new
  /// drawing gets there with the first call. Fails with a [WoImageGoneException] if the picture is
  /// not there any more.
  ///
  /// [picture] makes a PNG of a drawing, for documents and programs that cannot show it.
  FutureOr<void> replace(Uint8List file, {Future<Uint8List> Function()? picture});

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

/// The same for an SVG drawing and the drawing program.
Future<WoImageEditor> Function(WoEmbeddedImage drawing)? woEditDrawing;
