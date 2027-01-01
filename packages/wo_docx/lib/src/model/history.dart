part of '../../wo_docx.dart';

/// A selection in the model: [caret] is where the caret is, [anchor] the
/// other end (equal to [caret] without a selection).
typedef WoTextSelection = ({WoTextPoint anchor, WoTextPoint caret});

/// What the user does in one step (typing a word, Enter, deleting a
/// selection, a paste): one or more [WoChange]s that are undone and done
/// again together. A transaction is the unit that will later be sent to
/// the other editors of a shared document.
class WoTransaction {
  WoTransaction._(this.label, this.selectionBefore, this.mergeKey, this._id);

  /// What the transaction did, for "Undo ..." (as the command label,
  /// translated when shown).
  final String label;

  /// The selection before the transaction, restored when it is undone;
  /// null if the caller gave none (then the caret goes where the first
  /// change was made).
  final WoTextSelection? selectionBefore;

  /// Transactions with the same key that follow each other are merged into
  /// one (the characters typed one after another undo together), if the
  /// second one starts where the first one left the caret; null for none.
  final String? mergeKey;

  final int _id;
  final List<WoChange> _changes = <WoChange>[];

  /// The changes, in the order they were applied.
  List<WoChange> get changes => List<WoChange>.unmodifiable(_changes);

  /// The selection after an undo: [selectionBefore], or the caret where the
  /// first change was made.
  WoTextSelection get _undoneSelection {
    final WoTextSelection? before = selectionBefore;
    if (before != null) return before;
    final WoTextPoint caret = _changes.first.caret;
    return (anchor: caret, caret: caret);
  }

  /// The selection after the transaction: the caret after its last change.
  WoTextSelection get _doneSelection {
    final WoTextPoint caret = _changes.last.caret;
    return (anchor: caret, caret: caret);
  }
}

/// The undo history of a document: [WoTransaction]s that can be undone and
/// done again, and whether the document differs from its saved state.
///
/// ```dart
/// final WoHistory history = WoHistory(document);
/// history.transact('Enter', () {
///   history.apply(WoSplitParagraph(paragraph, 5));
/// }, selection: (anchor: point, caret: point));
/// history.undo(); // the paragraph is one again
/// ```
///
/// Every edit of the document goes through [apply] while the history is
/// used; edits applied to the document directly would break the order the
/// changes are undone in.
class WoHistory {
  /// The history of [document], empty; the document counts as saved.
  WoHistory(this.document);

  /// The document.
  final WoDocument document;

  final List<WoTransaction> _undo = <WoTransaction>[];
  final List<WoTransaction> _redo = <WoTransaction>[];
  final List<void Function()> _listeners = <void Function()>[];
  WoTransaction? _open;

  /// Gives the edit that is to follow a transaction, as part of it, or null
  /// for none; it gets the caret after the transaction. (A text box becomes
  /// as high as its text: only the layout knows how high that is.)
  WoEdit? Function(WoTextPoint caret)? followUp;

  int _nextId = 1;
  int _savedVersion = 0;

  // ---- State ----

  /// Whether there is a transaction to undo.
  bool get canUndo => _open == null && _undo.isNotEmpty;

  /// Whether there is a transaction to do again.
  bool get canRedo => _open == null && _redo.isNotEmpty;

  /// The label of the transaction [undo] undoes, null if none.
  String? get undoLabel => canUndo ? _undo.last.label : null;

  /// The label of the transaction [redo] does again, null if none.
  String? get redoLabel => canRedo ? _redo.last.label : null;

  /// The state of the document: a number that changes with every
  /// transaction, undo and redo, and is the same again when the document
  /// is back in a state it was in (0 for the state it was read in).
  int get version => _undo.isEmpty ? 0 : _undo.last._id;

  /// Whether the document differs from the state it was last saved in
  /// (or read in): false again after undoing everything since then.
  bool get isModified => version != _savedVersion;

  /// Notes that the document was saved in the state [version] (by default
  /// the current one; give the version taken when the saved bytes were
  /// made, if the document may have changed while they were written).
  void markSaved([int? version]) {
    _savedVersion = version ?? this.version;
    _notify();
  }

  /// Calls [listener] after every change of the history (a transaction, an
  /// undo or redo, [markSaved]).
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener added with [addListener].
  void removeListener(void Function() listener) => _listeners.remove(listener);

  // ---- Editing ----

  /// Runs [body], which applies edits with [apply], as one transaction
  /// named [label]. [selection] is the selection before it, restored by
  /// [undo]. With a [mergeKey] it is merged into the transaction before if
  /// that has the same key, [selection] is where that one left the caret
  /// (the user did not move it in between) and the document was not saved
  /// in between. If
  /// [body] throws, the changes it made are undone and the exception is
  /// passed on.
  T transact<T>(String label, T Function() body, {WoTextSelection? selection, String? mergeKey}) {
    if (_open != null) {
      throw StateError('A transaction is already open');
    }
    final WoTransaction transaction = WoTransaction._(label, selection, mergeKey, _nextId++);
    _open = transaction;
    final T result;
    try {
      result = body();
      if (transaction._changes.isNotEmpty) {
        final WoEdit? next = followUp?.call(transaction._changes.last.caret);
        if (next != null) apply(next);
      }
    } on Object {
      _open = null;
      for (final WoChange change in transaction._changes.reversed) {
        change.undo();
      }
      rethrow;
    }
    _open = null;
    _commit(transaction);
    return result;
  }

  /// Applies [edit] in the open transaction (see [transact]); without one,
  /// as a transaction of its own named [label].
  WoChange apply(WoEdit edit, {String label = ''}) {
    final WoTransaction? open = _open;
    if (open == null) {
      return transact(label, () => apply(edit));
    }
    final WoChange change = document.apply(edit);
    open._changes.add(change);
    return change;
  }

  void _commit(WoTransaction transaction) {
    if (transaction._changes.isEmpty) return;
    _redo.clear();
    final WoTransaction? last = _undo.isEmpty ? null : _undo.last;
    if (last != null &&
        transaction.mergeKey != null &&
        last.mergeKey == transaction.mergeKey &&
        (transaction.selectionBefore == null || transaction.selectionBefore == last._doneSelection) &&
        last._id != _savedVersion) {
      // merged: the last transaction gets the new id, so that the version
      // changes
      final WoTransaction merged = WoTransaction._(last.label, last.selectionBefore, last.mergeKey, transaction._id)
        .._changes.addAll(last._changes)
        .._changes.addAll(transaction._changes);
      _undo[_undo.length - 1] = merged;
    } else {
      _undo.add(transaction);
    }
    _notify();
  }

  // ---- Undo and redo ----

  /// Undoes the last transaction and returns the selection before it; null
  /// if there is nothing to undo.
  WoTextSelection? undo() {
    if (!canUndo) return null;
    final WoTransaction transaction = _undo.removeLast();
    for (final WoChange change in transaction._changes.reversed) {
      change.undo();
    }
    _redo.add(transaction);
    _notify();
    return transaction._undoneSelection;
  }

  /// Does the last undone transaction again and returns the selection
  /// after it; null if there is nothing to do again.
  WoTextSelection? redo() {
    if (!canRedo) return null;
    final WoTransaction transaction = _redo.removeLast();
    for (final WoChange change in transaction._changes) {
      change.redo();
    }
    _undo.add(transaction);
    _notify();
    return transaction._doneSelection;
  }

  /// The selection after the last transaction, null if there is none.
  WoTextSelection? get selectionAfterLast => _undo.isEmpty ? null : _undo.last._doneSelection;

  void _notify() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}
