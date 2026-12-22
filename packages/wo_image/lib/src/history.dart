part of '../wo_image.dart';

/// Called with the pixels that changed.
typedef WoImageListener = void Function(WoImageRect changed);

/// The edits of an image, for undo and redo. Every change of an image the
/// user works on goes through [apply].
///
/// Each step keeps a copy of the pixels its edit changed, so that undo
/// puts them back; redo applies the edit again.
class WoImageHistory {
  /// Creates the history of [image]; the image counts as saved.
  WoImageHistory(this.image);

  /// The image the edits change.
  final WoImage image;

  final List<_WoImageStep> _done = <_WoImageStep>[];
  final List<_WoImageStep> _undone = <_WoImageStep>[];
  final List<WoImageListener> _listeners = <WoImageListener>[];

  // the number of steps done when the image was saved; -1 when that state
  // can no longer be reached (a new edit after undo)
  int _savedAt = 0;

  /// Calls [listener] after every change of the image.
  void addListener(WoImageListener listener) => _listeners.add(listener);

  /// Stops calling [listener].
  void removeListener(WoImageListener listener) => _listeners.remove(listener);

  /// Applies [edit] to the image as a new step; the steps that were undone
  /// can no longer be redone.
  void apply(WoImageEdit edit) {
    final WoImageRect rect = edit.bounds(image);
    if (rect.isEmpty) {
      return;
    }
    final WoImage before = image.copyRect(rect);
    edit._apply(image);
    if (_savedAt > _done.length) {
      _savedAt = -1;
    }
    _done.add(_WoImageStep(edit, rect, before));
    _undone.clear();
    _notify(rect);
  }

  /// Whether there is a step to undo or to redo.
  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  /// Undoes the last step.
  void undo() {
    if (_done.isEmpty) {
      return;
    }
    final _WoImageStep step = _done.removeLast();
    image.paste(step.before, step.rect.left, step.rect.top);
    _undone.add(step);
    _notify(step.rect);
  }

  /// Applies the last undone step again.
  void redo() {
    if (_undone.isEmpty) {
      return;
    }
    final _WoImageStep step = _undone.removeLast();
    step.edit._apply(image);
    _done.add(step);
    _notify(step.rect);
  }

  /// Whether the image differs from the one last saved (false again when
  /// the changes are undone).
  bool get isModified => _savedAt != _done.length;

  /// The state of the image now, for [markSaved] after an asynchronous
  /// save: the number of steps done.
  int get savePoint => _done.length;

  /// Records that the image has been saved as it is now, or as it was at
  /// [savePoint] (the image may have changed while it was written).
  void markSaved([int? savePoint]) {
    _savedAt = savePoint ?? _done.length;
    _notify(const WoImageRect(0, 0, 0, 0));
  }

  void _notify(WoImageRect rect) {
    for (final WoImageListener listener in List<WoImageListener>.of(_listeners)) {
      listener(rect);
    }
  }
}

final class _WoImageStep {
  _WoImageStep(this.edit, this.rect, this.before);

  final WoImageEdit edit;
  final WoImageRect rect;
  final WoImage before;
}
