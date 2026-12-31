part of '../wo_drawing.dart';

/// The edits of a drawing, for undo and redo. Every change of a drawing the
/// user works on goes through [apply].
///
/// Each step keeps what its edit changed in the elements, and undo puts it back.
class WoDrawingHistory {
  /// Creates the history of [drawing]; the drawing counts as saved.
  WoDrawingHistory(this.drawing);

  /// The drawing the edits change.
  final WoDrawing drawing;

  final List<_Change> _done = <_Change>[];
  final List<_Change> _undone = <_Change>[];
  final List<void Function()> _listeners = <void Function()>[];
  _Change? _preview;

  // the number of steps done when the drawing was saved; -1 when that state
  // can no longer be reached (a new edit after undo)
  int _savedAt = 0;

  /// Calls [listener] after every change of the drawing.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Stops calling [listener].
  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Whether the drawing shows a preview, which is no step.
  bool get isPreview => _preview != null;

  /// Shows [edit] in the drawing without making it a step, in place of the last
  /// preview; null shows none. Every step and undo ends it.
  ///
  /// While something is moved with the mouse, each preview begins with the drawing as it was, so
  /// that nothing adds up.
  void preview(WoDrawingEdit? edit) {
    final bool had = _endPreview();
    if (edit != null) {
      final _Change change = _run(edit);
      if (!change.isEmpty) _preview = change;
    }
    if (had || _preview != null) _notify();
  }

  bool _endPreview() {
    final _Change? shown = _preview;
    if (shown == null) return false;
    shown.swap();
    _preview = null;
    return true;
  }

  _Change _run(WoDrawingEdit edit) {
    final _Change change = _Change(drawing);
    edit._apply(change);
    return change;
  }

  /// Applies [edit] as a new step; the steps that were undone can no longer be redone.
  /// Returns whether it changed anything: otherwise there is no step.
  bool apply(WoDrawingEdit edit) {
    final bool had = _endPreview();
    final _Change change = _run(edit);
    if (!change.isEmpty) _add(change);
    if (had || !change.isEmpty) _notify();
    return !change.isEmpty;
  }

  void _add(_Change change) {
    if (_savedAt > _done.length) _savedAt = -1;
    _undone.clear();
    _done.add(change);
  }

  /// Applies [edit] in place of the last step, e.g. while a colour is chosen. It is a
  /// step also when it changes nothing, so that it can be replaced again.
  void replaceLast(WoDrawingEdit edit) {
    _endPreview();
    _done.removeLast().swap();
    _add(_run(edit));
    _notify();
  }

  /// Whether there is a step to undo or to redo.
  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  /// Undoes the last step.
  void undo() => _move(_done, _undone);

  /// Does the last undone step again.
  void redo() => _move(_undone, _done);

  void _move(List<_Change> from, List<_Change> to) {
    final bool had = _endPreview();
    if (from.isNotEmpty) {
      final _Change change = from.removeLast()..swap();
      to.add(change);
      _notify();
    } else if (had) {
      _notify();
    }
  }

  /// Whether the drawing differs from the one last saved (false again when the changes are
  /// undone).
  bool get isModified => _savedAt != _done.length;

  /// The state of the drawing now, for [markSaved] after an asynchronous save: the number of
  /// steps done.
  int get savePoint => _done.length;

  /// Records that the drawing has been saved as it is now, or as it was at [savePoint] (it may
  /// have changed while it was written).
  void markSaved([int? savePoint]) {
    _savedAt = savePoint ?? _done.length;
    _notify();
  }

  void _notify() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}
