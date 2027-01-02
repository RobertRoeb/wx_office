// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// A picture of a document whose image is edited in the paint program, or whose drawing in the
// drawing program.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/wo_shell.dart';

import 'document_session.dart';

/// A picture while its image is open in the paint program ([woEditImage]), or its SVG drawing in
/// the drawing program ([woEditDrawing]). A new drawing gets into the document when it is saved
/// for the first time.
///
/// ```dart
/// final WoPictureEditing editing = WoPictureEditing(session, reference, image,
///     change: edit, onClosed: remove);
/// await editing.open();
/// ```
class WoPictureEditing implements WoEmbeddedImage {
  /// Edits the picture of [reference] in [session], which shows [image].
  /// [change] runs a change of the document if [session] is still shown, else
  /// it throws a [WoImageGoneException]; [onClosed] is called when the window
  /// of the paint program has gone.
  WoPictureEditing(WoDocumentSession session, WoPictureReference reference, WoImageData image,
      {required void Function(void Function() change) change, required void Function(WoPictureEditing) onClosed})
      : this._(session, reference, image.bytesToDecode, _shown(reference), null, change, onClosed);

  /// Edits the SVG drawing [svg] of the picture of [reference]; a turned or mirrored one as it was
  /// drawn.
  WoPictureEditing.drawing(WoDocumentSession session, WoPictureReference reference, Uint8List svg,
      {required void Function(void Function() change) change, required void Function(WoPictureEditing) onClosed})
      : this._(session, reference, svg, _upright, null, change, onClosed);

  /// Edits a new drawing, at first empty. [insert] puts it into the document, as one step that can
  /// be undone, and tells where it is.
  WoPictureEditing.newDrawing(WoDocumentSession session,
      {required WoPictureReference Function(WoImageData image) insert,
      required void Function(void Function() change) change,
      required void Function(WoPictureEditing) onClosed})
      : this._(session, null, utf8.encode(_empty), _upright, insert, change, onClosed);

  // (12.7 cm wide, which fits into most pages)
  static const String _empty =
      '<svg xmlns="http://www.w3.org/2000/svg" width="480" height="320" viewBox="0 0 480 320"/>';

  WoPictureEditing._(this.session, this._reference, this.bytes, this.shown, this._insert, this._change, this._onClosed);

  /// The document.
  final WoDocumentSession session;

  /// The picture; null as long as a new drawing is not in the document.
  WoPictureReference? get reference => _reference;
  WoPictureReference? _reference;

  final WoPictureReference Function(WoImageData image)? _insert;

  final void Function(void Function() change) _change;
  final void Function(WoPictureEditing) _onClosed;

  static const ({int quarterTurns, bool flipHorizontal, bool flipVertical}) _upright =
      (quarterTurns: 0, flipHorizontal: false, flipVertical: false);

  static ({int quarterTurns, bool flipHorizontal, bool flipVertical}) _shown(WoPictureReference reference) {
    final WoTextPoint at = reference.find()!;
    final WoPicture picture = reference.document.pictureAt(at.paragraph, at.offset)!;
    return (
      // (turned by another angle it is edited upright)
      quarterTurns: picture.rotation % 90 == 0 ? picture.rotation ~/ 90 : 0,
      flipHorizontal: picture.flipHorizontal,
      flipVertical: picture.flipVertical,
    );
  }

  @override
  final Uint8List bytes;

  @override
  final ({int quarterTurns, bool flipHorizontal, bool flipVertical}) shown;

  @override
  String get name => _isDrawing
      ? woTr('Drawing in {document}', args: <String, String>{'document': session.name})
      : woTr('Picture in {document}', args: <String, String>{'document': session.name});

  late final bool _isDrawing = WoImageData.read(bytes) == null;

  WoImageEditor? _editor;
  bool _isGivenUp = false;

  /// Opens the program; completes with an error if it cannot read the
  /// image.
  Future<void> open() async {
    final WoImageEditor editor = await (_isDrawing ? woEditDrawing! : woEditImage!)(this);
    _editor = editor;
    // the document was closed meanwhile
    if (_isGivenUp) editor.finish(() {});
  }

  /// Brings the program to the front.
  void show() => _editor?.showEditor();

  /// Closes the program, which asks whether to save, then calls [then];
  /// not if the user cancels.
  void finish(void Function() then) {
    final WoImageEditor? editor = _editor;
    if (editor != null) {
      editor.finish(then);
      return;
    }
    _isGivenUp = true;
    _onClosed(this);
    then();
  }

  @override
  FutureOr<void> replace(Uint8List file, {Future<Uint8List> Function()? picture}) {
    if (_isDrawing) return _replaceDrawing(file, picture!);
    _replace(WoImageData.read(file)!);
  }

  Future<void> _replaceDrawing(Uint8List file, Future<Uint8List> Function() picture) async {
    final WoSvgImage svg = WoSvgImage.read(file) ?? (throw const FormatException('the drawing has no size'));
    if (_reference != null && _reference!.find() == null) throw const WoImageGoneException();
    // the image beside it, for programs that show no SVG
    _replace(WoImageData.read(await picture())!.withSvg(svg));
  }

  void _replace(WoImageData image) {
    _change(() {
      final WoPictureReference? reference = _reference;
      if (reference == null) {
        _reference = _insert!(image);
        return;
      }
      final WoTextPoint? at = reference.find();
      if (at == null) throw const WoImageGoneException();
      session.history.transact(
          _isDrawing ? woTrMark('Edit drawing') : woTrMark('Edit picture'), () => reference.replace(session.history.apply, image),
          selection: (anchor: at, caret: (paragraph: at.paragraph, offset: at.offset + 1)));
    });
  }

  @override
  void editorClosed() => _onClosed(this);
}
