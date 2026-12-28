// A picture of a document whose image is edited in the paint program.

import 'dart:async';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/wo_shell.dart';

import 'document_session.dart';

/// A picture while its image is open in the paint program ([woEditImage]).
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
  WoPictureEditing(this.session, this.reference, WoImageData image,
      {required void Function(void Function() change) change, required void Function(WoPictureEditing) onClosed})
      : bytes = image.bytesToDecode,
        _change = change,
        _onClosed = onClosed,
        shown = _shown(reference);

  /// The document.
  final WoDocumentSession session;

  /// The picture.
  final WoPictureReference reference;

  final void Function(void Function() change) _change;
  final void Function(WoPictureEditing) _onClosed;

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
  String get name => woTr('Picture in {document}', args: <String, String>{'document': session.name});

  WoImageEditor? _editor;
  bool _isGivenUp = false;

  /// Opens the paint program; completes with an error if it cannot read the
  /// image.
  Future<void> open() async {
    final WoImageEditor editor = await woEditImage!(this);
    _editor = editor;
    // the document was closed meanwhile
    if (_isGivenUp) editor.finish(() {});
  }

  /// Brings the paint program to the front.
  void show() => _editor?.showEditor();

  /// Closes the paint program, which asks whether to save, then calls [then];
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
  void replace(Uint8List file) {
    final WoImageData image = WoImageData.read(file)!;
    _change(() {
      final WoTextPoint? at = reference.find();
      if (at == null) throw const WoImageGoneException();
      session.history.transact(
          woTrMark('Edit picture'), () => reference.replace(session.history.apply, image),
          selection: (anchor: at, caret: (paragraph: at.paragraph, offset: at.offset + 1)));
    });
  }

  @override
  void editorClosed() => _onClosed(this);
}
