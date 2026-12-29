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
  WoImageHistory(this._image);

  /// The image the edits change. It is another one after an edit that changes
  /// its size, or its undo.
  WoImage get image => _image;
  WoImage _image;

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

  // the pixels under the edits of the preview, in their order
  final List<(WoImageRect, WoImage)> _under = <(WoImageRect, WoImage)>[];

  /// Whether the image shows a preview, which is no step.
  bool get isPreview => _under.isNotEmpty;

  /// Shows [edit] in the image without making it a step, in place of the
  /// last preview; null shows none. Every step and undo ends it.
  void preview(WoImageEdit? edit) {
    WoImageRect changed = _endPreview();
    if (edit != null) changed = changed.union(_showPreview(edit));
    if (!changed.isEmpty) _notify(changed);
  }

  /// Shows [edit] above the preview: the next piece of a line drawn by hand,
  /// without drawing all of it again.
  void extendPreview(WoImageEdit edit) {
    final WoImageRect changed = _showPreview(edit);
    if (!changed.isEmpty) _notify(changed);
  }

  WoImageRect _showPreview(WoImageEdit edit) {
    final WoImageRect rect = edit.bounds(image);
    if (rect.isEmpty) return const WoImageRect(0, 0, 0, 0);
    _under.add((rect, image.copyRect(rect)));
    edit._apply(image);
    return rect;
  }

  // Puts the pixels under the preview back; returns where.
  WoImageRect _endPreview() {
    WoImageRect changed = const WoImageRect(0, 0, 0, 0);
    for (final (WoImageRect rect, WoImage pixels) in _under.reversed) {
      image.paste(pixels, rect.left, rect.top);
      changed = changed.union(rect);
    }
    _under.clear();
    return changed;
  }

  /// Applies [edit] to the image as a new step; the steps that were undone
  /// can no longer be redone.
  void apply(WoImageEdit edit) {
    preview(null);
    final WoImageRect changed = _apply(edit);
    if (!changed.isEmpty) _notify(changed);
  }

  /// The edit of the last step, null if there is none.
  WoImageEdit? get lastEdit => _done.isEmpty ? null : _done.last.edit;

  /// Applies [edit] in place of the last step: a pasted or moved part is
  /// moved on. It is a step also when it changes nothing (a part moved out of
  /// the image), so that it can be replaced again.
  void replaceLast(WoImageEdit edit) {
    preview(null);
    final WoImageRect undone = _revert(_done.removeLast());
    final WoImageRect changed = _apply(edit, always: true).union(undone);
    if (!changed.isEmpty) _notify(changed);
  }

  // Returns what has changed, empty if nothing (then there is a step only
  // with [always]).
  WoImageRect _apply(WoImageEdit edit, {bool always = false}) {
    final WoImageRect bounds = edit.bounds(image);
    final WoImageRect rect = bounds.isEmpty ? const WoImageRect(0, 0, 0, 0) : bounds;
    final WoImage? resized = rect.isEmpty && !always ? null : edit._resized(image);
    if (rect.isEmpty && !always) {
      return rect;
    }
    if (_savedAt > _done.length) {
      _savedAt = -1;
    }
    _undone.clear();
    if (resized != null) {
      _done.add(_WoImageStep(edit, null, image));
      _image = resized;
      return resized.bounds;
    }
    _done.add(_WoImageStep(edit, rect, image.copyRect(rect)));
    edit._apply(image);
    return rect;
  }

  // Undoes [step]; returns what has changed.
  WoImageRect _revert(_WoImageStep step) {
    final WoImageRect? rect = step.rect;
    if (rect == null) {
      _image = step.before;
      return image.bounds;
    }
    image.paste(step.before, rect.left, rect.top);
    return rect;
  }

  /// Whether there is a step to undo or to redo.
  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  /// Undoes the last step.
  void undo() {
    preview(null);
    if (_done.isEmpty) {
      return;
    }
    final _WoImageStep step = _done.removeLast();
    final WoImageRect changed = _revert(step);
    _undone.add(step);
    _notify(changed);
  }

  /// Applies the last undone step again.
  void redo() {
    preview(null);
    if (_undone.isEmpty) {
      return;
    }
    final _WoImageStep step = _undone.removeLast();
    final WoImageRect? rect = step.rect;
    if (rect == null) {
      _image = step.edit._resized(image)!;
    } else {
      step.edit._apply(image);
    }
    _done.add(step);
    _notify(rect ?? image.bounds);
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
  // what it changed, and the pixels there before; null: the size of the
  // image, [before] is the whole one
  final WoImageRect? rect;
  final WoImage before;
}
