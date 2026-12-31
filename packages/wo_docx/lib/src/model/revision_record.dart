// Recording changes while editing: what the edits mark instead of just doing
// it.

part of '../../wo_docx.dart';

/// Switches the recording of changes on or off ([WoTracking.isTracking]), for
/// the document (`w:trackRevisions`). The caret stays at [caret].
final class WoSetTracking extends WoEdit {
  /// Creates the edit.
  const WoSetTracking(this.value, {required this.caret});

  /// Whether changes are recorded.
  final bool value;

  /// Where the caret is before and after the edit.
  final WoTextPoint caret;
}

/// Recording changes while editing.
///
/// While [isTracking], [WoDocument.apply] marks what the edits do as tracked
/// changes of [WoDocument.editorName]:
///
/// - Inserted text, paragraphs, tables and rows are marked as inserted.
/// - Deleted text stays, marked as deleted, and takes no place in
///   [WoParagraph.text] any more, so offsets are the same as without
///   recording. Only what the same person has inserted is really deleted.
///   Paragraphs deleted across their ends are not joined: the first one gets
///   a deleted mark ([WoTrackedChanges.trackedMark]).
/// - Text, paragraphs and paragraph marks keep their earlier formatting beside
///   the new one.
///
/// Not recorded, but just done: changes of pictures, columns and cells of
/// tables, their formatting, links, page setup, headers and footers as such
/// (text in them is), comments and tables of contents.
extension WoTracking on WoDocument {
  /// Whether changes are recorded ([WoSetTracking]).
  bool get isTracking {
    final String? part = package.settingsPart;
    if (part == null) return false;
    final XmlElement? setting = _childW(package.xmlOf(part).rootElement, 'trackRevisions');
    return setting != null && _onOff(setting);
  }
}

const Set<String> _revisionMarks = <String>{'ins', 'del', 'moveFrom', 'moveTo'};

bool _isRevisionMark(XmlNode n) =>
    n is XmlElement && n.name.namespaceUri == woNsW && _revisionMarks.contains(n.name.local);

// Takes the tracked changes of its mark from the paragraph [p].
void _dropMarks(XmlElement p) {
  final XmlElement? pPr = _childW(p, 'pPr');
  final XmlElement? rPr = pPr == null ? null : _childW(pPr, 'rPr');
  if (rPr == null) return;
  rPr.children.removeWhere(_isRevisionMark);
  if (rPr.children.isEmpty) pPr!.children.remove(rPr);
}

// Marks what one edit does in the XML as changes of one person.
class _ChangeRecorder {
  _ChangeRecorder(this.document)
      : author = document.editorName,
        date = '${document.clock().toLocal().toIso8601String().split('.').first}Z';

  final WoDocument document;
  final String author;
  final String date;

  XmlElement _new(XmlElement context, String local) => _newW(context, local)
    ..attributes.addAll(<XmlAttribute>[
      _newAttrW(context, 'id', '${document._newRevisionId()}'),
      _newAttrW(context, 'author', author),
      _newAttrW(context, 'date', date),
    ]);

  bool _isMine(XmlNode? e, String local) =>
      e != null && _isW(e, local) && (_attrW(e as XmlElement, 'author') ?? '') == author;

  // The insertion or move that the live [run] is in, null if in none.
  static XmlElement? _insertionOf(XmlElement run) {
    for (XmlNode? n = run.parent; n is XmlElement && !_isW(n, 'p'); n = n.parent) {
      if (_isW(n, 'ins') || _isW(n, 'moveTo')) return n;
    }
    return null;
  }

  bool _isMyText(XmlElement run) => _isMine(_insertionOf(run), 'ins');

  static XmlElement? _markOf(XmlElement p) {
    final XmlElement? pPr = _childW(p, 'pPr');
    return pPr == null ? null : _childW(pPr, 'rPr');
  }

  bool _isMyMark(XmlElement? properties) =>
      properties != null && properties.childElements.any((XmlElement e) => _isMine(e, 'ins'));

  // ---- Text

  // The text from [start] to [end] of [p] was inserted. [behind]: it goes
  // behind text deleted there, which it replaces.
  void insertRange(XmlElement p, int start, int end, {bool behind = false}) {
    if (end <= start) return;
    bool isIn((XmlElement, int) r) => _lengthOf(r.$1) > 0 && r.$2 < end && r.$2 + _lengthOf(r.$1) > start;
    // (typing goes on in one run)
    if (_runsWithStarts(p).where(isIn).every(((XmlElement, int) r) => _isMyText(r.$1))) return;
    _splitRunAt(p, end);
    _splitRunAt(p, start);
    final List<XmlElement> runs = <XmlElement>[
      for (final (XmlElement, int) r in _runsWithStarts(p))
        if (isIn(r)) r.$1,
    ];
    insertRuns(runs);
    if (!behind) return;
    final XmlElement insertion = _insertionOf(runs.first)!;
    if (_lengthOf(insertion) != end - start) return;
    final List<XmlNode> siblings = insertion.parent!.children;
    final int at = siblings.indexOf(insertion);
    int to = at + 1;
    while (to < siblings.length && (_isW(siblings[to], 'del') || _isW(siblings[to], 'moveFrom'))) {
      to++;
    }
    siblings.removeAt(at);
    siblings.insert(to - 1, insertion);
  }

  // The [runs] were inserted.
  void insertRuns(Iterable<XmlElement> runs) {
    for (final XmlElement run in runs.toList()) {
      final XmlElement? around = _insertionOf(run);
      if (_isMine(around, 'ins')) continue;
      if (around != null && identical(run.parent, around)) _takeOut(run, around);
      _wrap(run, 'ins');
    }
  }

  // Moves [run] out of the insertion [around] of somebody else, which is split
  // there.
  void _takeOut(XmlElement run, XmlElement around) {
    final List<XmlNode> siblings = around.parent!.children;
    final int at = around.children.indexOf(run);
    final List<XmlNode> rest = around.children.sublist(at + 1);
    around.children.removeRange(at, around.children.length);
    int index = siblings.indexOf(around) + 1;
    siblings.insert(index++, run);
    if (rest.isNotEmpty) {
      final XmlElement second = _shell(around)..children.addAll(rest);
      _setAttrW(second, 'id', '${document._newRevisionId()}');
      siblings.insert(index, second);
    }
    if (around.children.isEmpty) siblings.remove(around);
  }

  // Puts [run] into a mark [local] (`ins`, `del`) of its own, or into that
  // beside it.
  void _wrap(XmlElement run, String local) {
    final List<XmlNode> siblings = run.parent!.children;
    int at = siblings.indexOf(run);
    siblings.removeAt(at);
    XmlElement mark;
    if (at > 0 && _isMine(siblings[at - 1], local)) {
      mark = siblings[--at] as XmlElement;
    } else {
      siblings.insert(at, mark = _new(run, local));
    }
    mark.children.add(run);
    void takeIn(int index) {
      final XmlElement next = siblings.removeAt(index) as XmlElement;
      final List<XmlNode> content = next.children.toList();
      next.children.clear();
      mark.children.addAll(content);
    }

    if (at + 1 < siblings.length && _isMine(siblings[at + 1], local)) takeIn(at + 1);
    // a text replaced around what was inserted for it: all of it before that
    if (local == 'del' && at + 2 < siblings.length && _isMine(siblings[at + 1], 'ins') && _isMine(siblings[at + 2], 'del')) {
      takeIn(at + 2);
    }
  }

  // The text from [start] to [end] of [p] is to be deleted.
  void deleteRange(XmlElement p, int start, int end) {
    if (end <= start) return;
    _splitRunAt(p, end);
    _splitRunAt(p, start);
    final Set<XmlElement> gone = Set<XmlElement>.identity();
    for (final (XmlElement run, int at) in _runsWithStarts(p)) {
      final int length = _lengthOf(run);
      if (length > 0 && at >= start && at + length <= end) gone.add(run);
    }
    // a field goes with its instruction
    for (final _OpenField f in _wholeFields(p)) {
      if (f.begin >= start && f.end! <= end && f.end! > f.begin) gone.addAll(f.runs(p));
    }
    bool marked = false;
    XmlElement? removed;
    for (final XmlElement run in WoParagraph._runElements(p).toList()) {
      if (!gone.contains(run)) continue;
      if (_isMyText(run)) {
        removed = run;
        _remove(run);
      } else {
        marked = true;
        for (final XmlElement text in run.childElements.toList()) {
          final String? local = _isW(text, 't') ? 'delText' : _isW(text, 'instrText') ? 'delInstrText' : null;
          if (local == null) continue;
          run.children[run.children.indexOf(text)] = _newW(text, local)
            ..attributes.addAll(text.attributes.map((XmlAttribute a) => a.copy()))
            ..children.addAll(text.children.map((XmlNode n) => n.copy()));
        }
        _wrap(run, 'del');
      }
    }
    if (removed != null && _formattingOfDeleted(p) == null && WoParagraph._runElements(p).isEmpty) {
      // for the formatting of what is typed next
      p.children.add(_shell(removed));
    }
    if (!marked) _removeEmptyComments(p, start);
  }

  static void _remove(XmlElement run) {
    XmlElement node = run;
    while (true) {
      final XmlElement parent = node.parent! as XmlElement;
      parent.children.remove(node);
      if (_isW(parent, 'p') || !parent.childElements.every(_isProperties)) return;
      if (!_wrappers.contains(parent.name.local) && parent.name.local != 'fldSimple') return;
      node = parent;
    }
  }

  // ---- Paragraphs and tables

  // The end of the paragraph [p] was inserted.
  void insertMark(XmlElement p) {
    _dropMarks(p);
    XmlElement? pPr = _childW(p, 'pPr');
    if (pPr == null) p.children.insert(0, pPr = _newW(p, 'pPr'));
    _ensureChildW(pPr, 'rPr', _pPrOrder).children.insert(0, _new(p, 'ins'));
  }

  // The end of the paragraph [p] is to be deleted: joined with the next one if
  // the same person has inserted it.
  void deleteMark(XmlElement p) {
    if (_isMyMark(_markOf(p))) {
      _dropMarks(p);
      _joinWithNext(p, byDeletion: true);
      return;
    }
    XmlElement? pPr = _childW(p, 'pPr');
    if (pPr == null) p.children.insert(0, pPr = _newW(p, 'pPr'));
    final XmlElement rPr = _ensureChildW(pPr, 'rPr', _pPrOrder);
    if (rPr.childElements.any((XmlElement e) => _isW(e, 'del') || _isW(e, 'moveFrom'))) return;
    rPr.children.insert(rPr.children.where(_isRevisionMark).length, _new(p, 'del'));
  }

  // The text from [from] in [first] to [to] in [last], a later paragraph beside
  // it, is to be deleted with what is in between.
  void deleteAcross(XmlElement first, int from, XmlElement last, int to) {
    if (identical(first, last)) return deleteRange(first, from, to);
    final List<XmlNode> siblings = first.parent!.children;
    final List<XmlNode> between = siblings.sublist(siblings.indexOf(first) + 1, siblings.indexOf(last));
    deleteRange(first, from, _lengthOf(first));
    between.forEach(deleteBlock);
    deleteRange(last, 0, to);
    for (final XmlNode node in <XmlNode>[first, ...between].reversed) {
      if (_isW(node, 'p')) deleteMark(node as XmlElement);
    }
  }

  // The content of the paragraph or table [block] is to be deleted (not the end
  // of the paragraph).
  void deleteBlock(XmlNode block) {
    if (block is! XmlElement) return;
    if (_isW(block, 'p')) return deleteRange(block, 0, _lengthOf(block));
    if (!_isW(block, 'tbl')) return block.childElements.toList().forEach(deleteBlock);
    bool removed = false;
    for (final XmlElement tr in block.descendantElements.where((XmlElement e) => _isW(e, 'tr')).toList()) {
      if (!isMyRow(tr)) {
        deleteRow(tr);
      } else {
        tr.parent?.children.remove(tr);
        removed = true;
      }
    }
    if (!block.descendantElements.any((XmlElement e) => _isW(e, 'tc'))) {
      block.parent!.children.remove(block);
    } else if (removed) {
      _TableGrid(block).write();
    }
  }

  // Whether the table row [tr] was inserted by the same person.
  bool isMyRow(XmlElement tr) => _isMyMark(_childW(tr, 'trPr'));

  void insertRow(XmlElement tr) => _insertOrdered(_rowProperties(tr), _new(tr, 'ins'), 'ins', _trPrOrder);

  void deleteRow(XmlElement tr) {
    for (final XmlElement p in tr.descendantElements.where((XmlElement e) => _isW(e, 'p')).toList()) {
      deleteRange(p, 0, _lengthOf(p));
    }
    final XmlElement trPr = _rowProperties(tr);
    if (_childW(trPr, 'del') == null) _insertOrdered(trPr, _new(tr, 'del'), 'del', _trPrOrder);
  }

  // ---- Formatting

  static String _describe(Iterable<XmlNode> properties) => properties.map((XmlNode n) => n.toXmlString()).join();

  // The properties [local] of [owner] were [before] (a copy): keeps them beside
  // those of now, if they differ.
  void _track(XmlElement owner, String local, XmlElement? before, Set<String> without, List<String> order) {
    List<XmlNode> clean(XmlElement? properties) => <XmlNode>[
          for (final XmlElement e in properties?.childElements ?? const <XmlElement>[])
            if (!(e.name.namespaceUri == woNsW && without.contains(e.name.local))) e.copy(),
        ];
    XmlElement? now = _childW(owner, local);
    final XmlElement? change = now == null ? null : _childW(now, '${local}Change');
    if (change != null) {
      // changed before: what counts is the difference to the first state
      if (_describe(clean(_childW(change, local))) == _describe(clean(now))) {
        now!.children.remove(change);
        if (now.children.isEmpty) owner.children.remove(now);
      }
      return;
    }
    final List<XmlNode> old = clean(before);
    if (_describe(old) == _describe(clean(now))) return;
    if (now == null) {
      now = _newW(owner, local);
      _isW(owner, 'pPr') ? _insertOrdered(owner, now, local, _pPrOrder) : owner.children.insert(0, now);
    }
    _insertOrdered(now, _new(owner, '${local}Change')..children.add(_newW(owner, local)..children.addAll(old)),
        '${local}Change', order);
  }

  // The run formatting of [owner] (a run, or the properties of a paragraph for
  // its mark) was [before].
  void formatted(XmlElement owner, XmlElement? before) {
    if (_isW(owner, 'r') ? _isMyText(owner) : _isMyMark(_childW(owner, 'rPr'))) return;
    _track(owner, 'rPr', before, const <String>{..._revisionMarks, 'rPrChange'}, _rPrOrder);
  }

  // Lets [change] change the properties of [paragraphs].
  void formatParagraphs(List<XmlElement> paragraphs, void Function() change) {
    final List<XmlElement?> before = <XmlElement?>[for (final XmlElement p in paragraphs) _childW(p, 'pPr')?.copy()];
    change();
    for (int i = 0; i < paragraphs.length; i++) {
      final XmlElement p = paragraphs[i];
      // (a paragraph of one's own)
      if (_isMyMark(_markOf(p)) &&
          _formattingOfDeleted(p) == null &&
          WoParagraph._runElements(p).every(_isMyText)) {
        continue;
      }
      _track(p, 'pPr', before[i], const <String>{'rPr', 'sectPr', 'pPrChange'}, _pPrOrder);
    }
  }
}

// The last deleted run of the paragraph [p], for the formatting of text typed
// where there is no other; null if there is none.
XmlElement? _formattingOfDeleted(XmlElement p) => p.descendantElements
    .where((XmlElement e) => _isW(e, 'r') && e.parent != null && (_isW(e.parent!, 'del') || _isW(e.parent!, 'moveFrom')))
    .lastOrNull;

extension on WoDocument {
  // An id for a tracked change that no other one has.
  int _newRevisionId() {
    int? next = _nextRevisionId;
    if (next == null) {
      next = 0;
      for (final String part in storyParts) {
        for (final XmlElement e in package.xmlOf(part).rootElement.descendantElements) {
          if (_isRevisionMark(e) || _isFormatChange(e) || _isW(e, 'bookmarkStart')) {
            next = max(next!, (_int(_attrW(e, 'id')) ?? -1) + 1);
          }
        }
      }
    }
    _nextRevisionId = next! + 1;
    return next;
  }

  WoChange _setTracking(WoSetTracking edit) => _setSetting(edit, 'trackRevisions', edit.value, edit.caret);
}
