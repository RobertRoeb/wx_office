// Tracked changes as the user sees them (WoTrackedChange), and accepting and
// rejecting them.

part of '../../wo_docx.dart';

/// What a [WoTrackedChange] did.
enum WoTrackedChangeKind {
  /// Text, paragraphs or table rows were inserted.
  insertion,

  /// Text, paragraphs or table rows were deleted.
  deletion,

  /// Text was moved away from here.
  moveFrom,

  /// Text was moved here.
  moveTo,

  /// The formatting of text, paragraphs, tables or sections was changed.
  formatting,
}

/// A tracked change as the user sees it: all that one person inserted (or
/// deleted, …) in one piece, also over several runs, paragraphs and table
/// rows, which are single changes in the file. See
/// [WoTrackedChangeList.trackedChanges].
///
/// It belongs to the document as it was when it was read: after an edit read the
/// changes again.
class WoTrackedChange {
  WoTrackedChange._(this.kind, this.author, this.date, this._start) : _end = _start;

  /// What was done.
  final WoTrackedChangeKind kind;

  /// Who did it, empty if not known.
  final String author;

  /// When its first part was done, null if not known.
  final DateTime? date;

  final WoTextPoint _start;
  WoTextPoint _end;
  final List<XmlElement> _elements = <XmlElement>[];
  final StringBuffer _text = StringBuffer();

  // the names of the moves it is a part of
  final Set<String> _moves = <String>{};

  /// Where it begins.
  WoTextPoint get start => _start;

  /// Where it ends. The same as [start] for a deletion: deleted text takes no
  /// place in the text.
  WoTextPoint get end => _end;

  /// The text that was inserted, deleted or moved, with `\n` for the end of a
  /// paragraph; empty for formatting.
  String get text => _text.toString();

  /// Two are equal if they begin with the same element of the file.
  @override
  bool operator ==(Object other) => other is WoTrackedChange && identical(other._elements.first, _elements.first);

  @override
  int get hashCode => identityHashCode(_elements.first);

  @override
  String toString() => 'WoTrackedChange(${kind.name}, $author, $text)';
}

/// Accepts or rejects tracked changes.
///
/// | | accepted | rejected |
/// | --- | --- | --- |
/// | inserted, moved here | stays | goes |
/// | deleted, moved away | goes | stays |
/// | formatting | stays as it is | as it was before |
///
/// Both halves of a move are always done together. Where a paragraph mark
/// goes, the paragraph is joined with the next one. The result then has the
/// formatting of the second paragraph if an insertion is rejected (its mark
/// is the original one), and that of the first if a deletion is accepted; if
/// one of them is empty, that of the other.
///
/// Inserted, deleted and merged single table cells are left as they are.
///
/// ```dart
/// final WoTrackedChange change = document.trackedChanges.first;
/// document.apply(WoResolveChanges(<WoTrackedChange>[change], change.start, accept: true));
/// document.apply(WoResolveChanges.all(caret, accept: false));
/// ```
final class WoResolveChanges extends WoEdit {
  /// Accepts or rejects [changes], which have just been read
  /// ([WoTrackedChangeList.trackedChanges]). [place] is a place in the text
  /// (the caret); the caret of the [WoChange] is that place afterwards.
  const WoResolveChanges(List<WoTrackedChange> this.changes, this.place, {required this.accept});

  /// Accepts or rejects all changes of the document: also those in headers,
  /// footers, notes, comments and text boxes.
  const WoResolveChanges.all(this.place, {required this.accept}) : changes = null;

  /// The changes, null for all.
  final List<WoTrackedChange>? changes;

  /// The place to be found again after the change.
  final WoTextPoint place;

  /// Whether they are accepted, not rejected.
  final bool accept;
}

const Set<String> _formatChanges = <String>{
  'rPrChange', 'pPrChange', 'sectPrChange', 'tblPrChange', 'tblPrExChange', 'tblGridChange', 'trPrChange', 'tcPrChange', //
};

const Set<String> _moveRanges = <String>{'moveFromRangeStart', 'moveFromRangeEnd', 'moveToRangeStart', 'moveToRangeEnd'};

// Marks between or in paragraphs that are no text.
const Set<String> _placeMarks = <String>{
  'bookmarkStart', 'bookmarkEnd', 'commentRangeStart', 'commentRangeEnd', 'proofErr', 'permStart', 'permEnd', //
  ..._moveRanges,
};

bool _isPlaceMark(XmlNode n) =>
    n is! XmlElement || n.name.namespaceUri == woNsW && _placeMarks.contains(n.name.local);

bool _isFormatChange(XmlElement e) => e.name.namespaceUri == woNsW && _formatChanges.contains(e.name.local);

// Whether [e] tracks a change that can be accepted and rejected.
bool _isTracked(XmlElement e) {
  if (_isFormatChange(e)) return true;
  if (WoRevision._kindOf(e) == null) return false;
  final XmlNode? parent = e.parent;
  if (parent is! XmlElement) return false;
  if (parent.name.namespaceUri != woNsW) return false; // (properties of formulas)
  return switch (parent.name.local) {
    'rPr' => parent.parent != null && _isW(parent.parent!, 'pPr'),
    'numPr' => false,
    _ => true,
  };
}

bool _isDeleting(WoRevisionKind kind) => kind == WoRevisionKind.deletion || kind == WoRevisionKind.moveFrom;

/// The tracked changes of a document.
extension WoTrackedChangeList on WoDocument {
  /// Whether there are changes that can be accepted or rejected, anywhere in
  /// the document.
  bool get hasTrackedChanges => storyParts
      .any((String part) => package.xmlOf(part).rootElement.descendantElements.any(_isTracked));

  /// The changes in the order of the text: the body, then headers, footers and
  /// notes. Those in text boxes and comments are not among them.
  List<WoTrackedChange> get trackedChanges {
    final _ChangeReader reader = _ChangeReader(this);
    final String? comments = package.partOfType(mainPart, _relComments);
    for (final String part in storyParts) {
      if (part != comments) reader.read(package.xmlOf(part).rootElement);
    }
    return reader.result;
  }
}

// Collects the changes of the text and joins what belongs together.
class _ChangeReader {
  _ChangeReader(this.document);

  final WoDocument document;
  final List<WoTrackedChange> result = <WoTrackedChange>[];

  // the changes that go on if the next piece is of the same kind and author
  final Map<WoTrackedChangeKind, WoTrackedChange> _open = <WoTrackedChangeKind, WoTrackedChange>{};
  // the names of the moves the reader is in, by the id of the range
  final Map<String, String> _ranges = <String, String>{};
  XmlElement? _last;

  void read(XmlElement root) {
    _open.clear();
    _ranges.clear();
    _last = null;
    _blocks(root, null);
  }

  WoTextPoint _point(XmlElement p, int offset) => (paragraph: WoParagraph._(document, p), offset: offset);

  WoTrackedChange _add(XmlElement element, WoTrackedChangeKind kind, WoTextPoint start, WoTextPoint end,
      {WoTrackedChange? into}) {
    final WoRevision revision = WoRevision._(element, WoRevisionKind.insertion);
    WoTrackedChange? change = into?.author == revision.author && into?.kind == kind ? into : _open[kind];
    if (change == null || change.author != revision.author) {
      result.add(change = WoTrackedChange._(kind, revision.author, revision.date, start));
    }
    change._elements.add(element);
    if (into != change) change._end = end;
    if (kind == WoTrackedChangeKind.moveFrom || kind == WoTrackedChangeKind.moveTo) {
      change._moves.addAll(_ranges.values);
    }
    return _open[kind] = change;
  }

  // Something that belongs only to changes of [kinds]: the others end.
  void _passed(Set<WoTrackedChangeKind> kinds) =>
      _open.removeWhere((WoTrackedChangeKind kind, WoTrackedChange change) => !kinds.contains(kind));

  static WoTrackedChangeKind _kindOf(WoRevisionKind kind) => switch (kind) {
        WoRevisionKind.insertion => WoTrackedChangeKind.insertion,
        WoRevisionKind.deletion => WoTrackedChangeKind.deletion,
        WoRevisionKind.moveFrom => WoTrackedChangeKind.moveFrom,
        WoRevisionKind.moveTo => WoTrackedChangeKind.moveTo,
      };

  void _range(XmlElement e) {
    final String id = '${e.name.local.startsWith('moveFrom')} ${_attrW(e, 'id')}';
    e.name.local.endsWith('Start') ? _ranges[id] = _attrW(e, 'name') ?? '' : _ranges.remove(id);
  }

  // [parent] holds paragraphs and tables; [row]: the change of the table row
  // around them.
  void _blocks(XmlElement parent, WoTrackedChange? row) {
    for (final XmlElement e in parent.childElements) {
      if (e.name.namespaceUri != woNsW) continue;
      final String local = e.name.local;
      if (local == 'p') {
        _paragraph(e, row);
      } else if (local == 'tbl') {
        _table(e, row);
      } else if (_moveRanges.contains(local)) {
        _range(e);
      } else if (local == 'sectPr') {
        final XmlElement? change = _childW(e, 'sectPrChange');
        final XmlElement? last = _last;
        if (change == null || last == null) continue;
        final WoTextPoint at = _point(last, _lengthOf(last));
        _add(change, WoTrackedChangeKind.formatting, at, at);
      } else if (!_isProperties(e)) {
        _blocks(e, row);
      }
    }
  }

  void _table(XmlElement table, WoTrackedChange? outer) {
    XmlElement? firstIn(XmlElement e) => e.descendantElements.where((XmlElement d) => _isW(d, 'p')).firstOrNull;
    // all that was changed at the table by one person is one change
    final Map<String, WoTrackedChange> formats = <String, WoTrackedChange>{};
    void format(XmlElement owner, XmlElement? properties) {
      final XmlElement? p = firstIn(owner);
      if (properties == null || p == null) return;
      for (final XmlElement e in properties.childElements.where(_isFormatChange)) {
        final String author = _attrW(e, 'author') ?? '';
        final WoTrackedChange? known = formats[author];
        if (known != null) {
          known._elements.add(e);
          continue;
        }
        _open.remove(WoTrackedChangeKind.formatting);
        // (the change of a grid has no author)
        formats[author] = _add(e, WoTrackedChangeKind.formatting, _point(p, 0), _point(p, 0));
      }
      _open.remove(WoTrackedChangeKind.formatting);
    }

    format(table, _childW(table, 'tblPr'));
    format(table, _childW(table, 'tblGrid'));
    void rows(XmlElement parent) {
      for (final XmlElement tr in parent.childElements) {
        if (!_isW(tr, 'tr')) {
          if (!_isProperties(tr) && !_isW(tr, 'tblGrid')) rows(tr);
          continue;
        }
        final XmlElement? trPr = _childW(tr, 'trPr');
        format(tr, _childW(tr, 'tblPrEx'));
        format(tr, trPr);
        WoTrackedChange? row = outer;
        final List<XmlElement> paragraphs = tr.descendantElements.where((XmlElement e) => _isW(e, 'p')).toList();
        if (trPr != null && paragraphs.isNotEmpty) {
          for (final XmlElement e in trPr.childElements) {
            final WoRevisionKind? kind = WoRevision._kindOf(e);
            if (kind == null) continue;
            row = _add(e, _kindOf(kind), _point(paragraphs.first, 0), _point(paragraphs.last, _lengthOf(paragraphs.last)));
          }
        }
        for (final XmlElement tc in tr.childElements) {
          format(tc, _childW(tc, 'tcPr'));
          _blocks(tc, row);
        }
        if (row == null) {
          _passed(const <WoTrackedChangeKind>{});
        } else {
          _open
            ..clear()
            ..[row.kind] = row;
        }
      }
    }

    rows(table);
  }

  void _paragraph(XmlElement p, WoTrackedChange? row) {
    _last = p;
    final XmlElement? pPr = _childW(p, 'pPr');
    final XmlElement? mark = pPr == null ? null : _childW(pPr, 'rPr');
    final int length = _lengthOf(p);
    final XmlElement? format = pPr == null ? null : _childW(pPr, 'pPrChange');
    if (format != null) _add(format, WoTrackedChangeKind.formatting, _point(p, 0), _point(p, length));
    _inlines(p, p, const <WoTrackedChange>[], row);
    // the paragraph mark
    XmlNode? next = p.nextSibling;
    while (next != null && _isPlaceMark(next)) {
      next = next.nextSibling;
    }
    final WoTextPoint at = _point(p, length);
    final WoTextPoint after = next != null && _isW(next, 'p') ? _point(next as XmlElement, 0) : at;
    final Set<WoTrackedChangeKind> kinds = <WoTrackedChangeKind>{};
    for (final XmlElement e in mark?.childElements ?? const <XmlElement>[]) {
      final WoRevisionKind? kind = WoRevision._kindOf(e);
      if (kind == null) continue;
      final WoTrackedChange change = _add(e, _kindOf(kind), at, _isDeleting(kind) ? at : after, into: row);
      change._text.write('\n');
      kinds.add(change.kind);
    }
    final XmlElement? sectPr = pPr == null ? null : _childW(pPr, 'sectPr');
    for (final XmlElement? e in <XmlElement?>[
      if (mark != null) _childW(mark, 'rPrChange'),
      if (sectPr != null) _childW(sectPr, 'sectPrChange'),
    ]) {
      if (e == null) continue;
      _add(e, WoTrackedChangeKind.formatting, at, at);
      kinds.add(WoTrackedChangeKind.formatting);
    }
    _passed(kinds);
    // the text of its text boxes, whose changes do not go on outside
    final Map<WoTrackedChangeKind, WoTrackedChange> open = Map<WoTrackedChangeKind, WoTrackedChange>.of(_open);
    for (final XmlElement box in _textBoxesIn(p)) {
      _open.clear();
      _blocks(box, null);
      _last = p;
      _open
        ..clear()
        ..addAll(open);
    }
  }

  // The runs and wrappers in [parent], which are parts of the changes [inside].
  void _inlines(XmlElement p, XmlElement parent, List<WoTrackedChange> inside, WoTrackedChange? row) {
    for (final XmlElement e in parent.childElements) {
      if (e.name.namespaceUri != woNsW || _isProperties(e)) continue;
      if (_moveRanges.contains(e.name.local)) {
        _range(e);
        continue;
      }
      final WoRevisionKind? kind = WoRevision._kindOf(e);
      if (kind != null) {
        final int start = _offsetIn(p, e);
        final bool gone = inside.any((WoTrackedChange c) => c.kind == WoTrackedChangeKind.deletion);
        final WoTrackedChange change = _add(e, _kindOf(kind), _point(p, start),
            _point(p, start + (gone || _isDeleting(kind) ? 0 : _lengthOf(e))), into: row);
        _inlines(p, e, <WoTrackedChange>[...inside, change], row);
      } else if (_isW(e, 'r')) {
        final XmlElement? rPr = _childW(e, 'rPr');
        final XmlElement? format = rPr == null ? null : _childW(rPr, 'rPrChange');
        final String text = WoTrackedChanges._deletedText(e);
        if (text.isEmpty && format == null) continue;
        for (final WoTrackedChange c in inside) {
          c._text.write(text);
        }
        if (format != null) {
          final int start = _offsetIn(p, e);
          final bool gone = inside.any((WoTrackedChange c) =>
              c.kind == WoTrackedChangeKind.deletion || c.kind == WoTrackedChangeKind.moveFrom);
          _add(format, WoTrackedChangeKind.formatting, _point(p, start), _point(p, start + (gone ? 0 : _lengthOf(e))));
        }
        _passed(<WoTrackedChangeKind>{
          for (final WoTrackedChange c in inside) c.kind,
          if (format != null) WoTrackedChangeKind.formatting,
        });
      } else {
        _inlines(p, _isW(e, 'sdt') ? _childW(e, 'sdtContent') ?? e : e, inside, row);
      }
    }
  }
}

extension on WoDocument {
  // ---- which elements

  // The elements of [changes] and those of the other halves of their moves.
  Set<XmlElement> _elementsOf(List<WoTrackedChange> changes) {
    final Set<XmlElement> result = Set<XmlElement>.identity();
    final Set<String> moves = <String>{};
    for (final WoTrackedChange change in changes) {
      result.addAll(change._elements);
      moves.addAll(change._moves);
    }
    // the same ones in the copy of a text box for older programs
    for (final XmlElement e in result.toList()) {
      final XmlElement? box = _textBoxAround(e);
      final XmlElement? other = box == null ? null : _otherTextBox(box);
      if (box == null || other == null) continue;
      final List<XmlElement> here = box.descendantElements.toList();
      final List<XmlElement> there = other.descendantElements.toList();
      final int index = here.indexWhere((XmlElement n) => identical(n, e));
      if (here.length == there.length && there[index].name == e.name) result.add(there[index]);
    }
    if (moves.isEmpty) return result;
    for (final WoTrackedChange change in trackedChanges) {
      if (change._moves.any(moves.contains)) result.addAll(change._elements);
    }
    // the marks around the moved text
    for (final String part in storyParts) {
      final Set<String> ids = <String>{};
      for (final XmlElement e in package.xmlOf(part).rootElement.descendantElements) {
        if (e.name.namespaceUri != woNsW || !_moveRanges.contains(e.name.local)) continue;
        final String id = '${e.name.local.startsWith('moveFrom')} ${_attrW(e, 'id')}';
        if (e.name.local.endsWith('Start') && moves.contains(_attrW(e, 'name') ?? '')) ids.add(id);
        if (ids.contains(id)) result.add(e);
      }
    }
    return result;
  }

  Set<XmlElement> _allTracked() => Set<XmlElement>.identity()
    ..addAll(<XmlElement>[
      for (final String part in storyParts)
        for (final XmlElement e in package.xmlOf(part).rootElement.descendantElements)
          if (_isTracked(e) || e.name.namespaceUri == woNsW && _moveRanges.contains(e.name.local)) e,
    ]);

  // The paragraph, table, … around [e] that is a child of the body, a header,
  // footer, note or comment.
  static XmlElement _blockOf(XmlElement e) {
    XmlElement node = e;
    while (true) {
      final XmlNode? parent = node.parent;
      if (parent is! XmlElement) throw const WoDocxException('the change is not in the document any more');
      if (const <String>{'body', 'hdr', 'ftr', 'footnote', 'endnote', 'comment'}.contains(parent.name.local) &&
          parent.name.namespaceUri == woNsW) {
        return node;
      }
      node = parent;
    }
  }

  // ---- the edit

  WoChange _resolveChanges(WoResolveChanges edit) {
    final List<WoTrackedChange>? changes = edit.changes;
    final Set<XmlElement> elements = changes == null ? _allTracked() : _elementsOf(changes);
    if (elements.isEmpty) throw const WoDocxException('there is no tracked change');
    final Map<XmlElement, Set<XmlElement>> containers = Map<XmlElement, Set<XmlElement>>.identity();
    for (final XmlElement e in elements) {
      final XmlElement block = _blockOf(e);
      (containers[block.parent! as XmlElement] ??= Set<XmlElement>.identity()).add(block);
    }
    final List<WoChange> done = <WoChange>[];
    WoTextPoint place = edit.place;
    try {
      for (final MapEntry<XmlElement, Set<XmlElement>> container in containers.entries) {
        for (final (XmlElement first, XmlElement last) in _rangesOf(container.key, container.value, elements)) {
          final WoTextPoint? moved = _resolveRange(edit, first, last, elements, place, done);
          if (moved != null) place = moved;
        }
      }
    } on Object {
      for (final WoChange change in done.reversed) {
        change.undo();
      }
      rethrow;
    }
    final WoChange main = done.removeLast();
    return WoChange._(this, edit, main._parent, main._start, main._before, main._after, (0, 0), (0, 0),
        also: done, fixedCaret: place, undoneCaret: edit.place);
  }

  // The [blocks] of [container] in pieces that follow each other. A paragraph
  // whose mark changes takes the next block along: it may be joined with it.
  static List<(XmlElement, XmlElement)> _rangesOf(XmlElement container, Set<XmlElement> blocks, Set<XmlElement> elements) {
    final List<(XmlElement, XmlElement)> result = <(XmlElement, XmlElement)>[];
    XmlElement? first;
    XmlElement? last;
    bool joins = false;
    for (final XmlElement e in container.childElements) {
      if (blocks.contains(e)) {
        first ??= e;
        last = e;
        joins = joins && _isPlaceMark(e) || _isW(e, 'p') && _markOfParagraph(e).any(elements.contains);
      } else if (joins && !_isW(e, 'sectPr')) {
        last = e;
        if (!_isPlaceMark(e)) joins = false;
      } else if (first != null) {
        result.add((first, last!));
        first = last = null;
        joins = false;
      }
    }
    if (first != null) result.add((first, last!));
    return result;
  }

  // The changes tracked in the mark of the paragraph [p].
  static Iterable<XmlElement> _markOfParagraph(XmlElement p) {
    final XmlElement? pPr = _childW(p, 'pPr');
    final XmlElement? rPr = pPr == null ? null : _childW(pPr, 'rPr');
    return rPr?.childElements.where((XmlElement e) => WoRevision._kindOf(e) != null) ?? const <XmlElement>[];
  }

  // Does the [elements] in the blocks from [first] to [last], in copies of
  // them, and adds the change to [done]. Returns where [place] is afterwards,
  // null if it is not in these blocks.
  WoTextPoint? _resolveRange(WoResolveChanges edit, XmlElement first, XmlElement last, Set<XmlElement> elements,
      WoTextPoint place, List<WoChange> done) {
    final XmlElement parent = first.parent! as XmlElement;
    _editRoot = _rootOf(parent);
    final int start = parent.children.indexOf(first);
    final int end = parent.children.indexOf(last) + 1;
    final List<XmlNode> before = parent.children.sublist(start, end);
    final int behind = parent.children.length - end;
    final List<XmlNode> working = <XmlNode>[for (final XmlNode n in before) n.copy()];
    // the copies of the elements, and those of the text up to the place
    final List<XmlElement> copies = <XmlElement>[];
    final XmlElement p = place.paragraph._element;
    final Map<XmlElement, int> textBefore = Map<XmlElement, int>.identity();
    for (final (XmlElement run, int at) in _runsWithStarts(p)) {
      if (at < place.offset) textBefore[run] = min(_lengthOf(run), place.offset - at);
    }
    final List<(XmlElement, int)> anchors = <(XmlElement, int)>[];
    XmlElement? paragraph;
    void match(XmlElement old, XmlElement copy) {
      if (elements.contains(old)) copies.add(copy);
      final int? length = textBefore[old];
      if (length != null) anchors.add((copy, length));
      if (identical(old, p)) paragraph = copy;
    }

    for (int i = 0; i < before.length; i++) {
      final XmlNode old = before[i];
      if (old is! XmlElement) continue;
      final XmlElement copy = working[i] as XmlElement;
      match(old, copy);
      final Iterator<XmlElement> inCopy = copy.descendantElements.iterator;
      for (final XmlElement e in old.descendantElements) {
        inCopy.moveNext();
        match(e, inCopy.current);
      }
    }
    final XmlElement? box = _textBoxAround(paragraph);
    parent.children.removeRange(start, end);
    parent.children.insertAll(start, working);
    try {
      _resolveElements(copies, accept: edit.accept);
    } on Object {
      parent.children.removeRange(start, parent.children.length - behind);
      parent.children.insertAll(start, before);
      rethrow;
    }
    final List<XmlNode> after = parent.children.sublist(start, parent.children.length - behind);
    _changed(parent);
    done.add(WoChange._(this, edit, parent, start, before, after, (0, 0), (0, 0)));
    if (paragraph == null) return null;
    // behind the last text before the place that is still there
    for (final (XmlElement run, int length) in anchors.reversed) {
      if (_rootOf(run) == null) continue;
      final XmlElement? around = _paragraphAround(run);
      if (around != null) return (paragraph: WoParagraph._(this, around), offset: _offsetIn(around, run) + length);
    }
    if (_rootOf(paragraph!) != null) return (paragraph: WoParagraph._(this, paragraph!), offset: 0);
    if (box != null && _rootOf(box) != null) {
      final WoParagraph? first = WoTextBox._(this, box).paragraphs.firstOrNull;
      if (first != null) return (paragraph: first, offset: 0);
    }
    // the paragraph is gone: the next one, or the end of the one before
    bool isShown(XmlElement e) => _isW(e, 'p') && !e.ancestors.any((XmlNode a) => _isW(a, 'txbxContent'));
    Iterable<XmlElement> paragraphsOf(XmlNode n) =>
        <XmlElement>[if (n is XmlElement) ...<XmlElement>[n, ...n.descendantElements]].where(isShown);
    final int joined = working.indexWhere((XmlNode n) => identical(n, paragraph) || paragraph!.ancestors.any((XmlNode a) => identical(a, n)));
    for (final XmlNode n in working.skip(max(0, joined))) {
      if (!identical(n.parent, parent)) continue;
      final XmlElement? found = paragraphsOf(n).firstOrNull;
      if (found != null) return (paragraph: WoParagraph._(this, found), offset: 0);
    }
    for (final XmlNode n in parent.children.skip(start + after.length)) {
      final XmlElement? found = paragraphsOf(n).firstOrNull;
      if (found != null) return (paragraph: WoParagraph._(this, found), offset: 0);
    }
    final XmlElement found = parent.children.take(start + after.length).expand(paragraphsOf).last;
    return (paragraph: WoParagraph._(this, found), offset: _lengthOf(found));
  }

  void _resolveElements(List<XmlElement> elements, {required bool accept}) {
    // the paragraphs whose mark changes, and whether it is a deletion that
    // takes it away, an insertion, or nothing
    final Map<XmlElement, WoRevisionKind?> marks = Map<XmlElement, WoRevisionKind?>.identity();
    final Set<XmlElement> tables = Set<XmlElement>.identity();
    for (final XmlElement e in elements) {
      final XmlNode? parentNode = e.parent;
      if (parentNode is! XmlElement) continue; // gone with what was around it
      final XmlElement parent = parentNode;
      if (_isFormatChange(e)) {
        accept ? parent.children.remove(e) : _restoreFormat(parent, e);
        continue;
      }
      final WoRevisionKind? kind = WoRevision._kindOf(e);
      if (kind == null) {
        parent.children.remove(e); // the marks around a move
        continue;
      }
      final bool goes = _isDeleting(kind) == accept;
      if (_isW(parent, 'rPr')) {
        parent.children.remove(e);
        final XmlElement pPr = parent.parent! as XmlElement;
        final XmlElement p = pPr.parent! as XmlElement;
        if (parent.children.isEmpty) pPr.children.remove(parent);
        if (pPr.children.isEmpty) p.children.remove(pPr);
        marks[p] = goes ? (marks[p] ?? kind) : marks[p];
      } else if (_isW(parent, 'trPr')) {
        parent.children.remove(e);
        if (!goes) continue;
        final XmlElement row = parent.parent! as XmlElement;
        XmlNode table = row;
        while (table.parent != null && !_isW(table, 'tbl')) {
          table = table.parent!;
        }
        if (table is XmlElement && _isW(table, 'tbl')) tables.add(table);
        row.parent?.children.remove(row);
      } else if (goes) {
        _removeTracked(parent, e);
      } else {
        _unwrap(parent, e, deleted: kind == WoRevisionKind.deletion);
      }
    }
    for (final XmlElement table in tables) {
      if (table.descendantElements.any((XmlElement e) => _isW(e, 'tc'))) {
        _TableGrid(table).write();
      } else {
        table.parent?.children.remove(table);
      }
    }
    // from the last one, so that several are joined one after the other
    for (final MapEntry<XmlElement, WoRevisionKind?> e in marks.entries.toList().reversed) {
      if (e.value != null) _joinWithNext(e.key, byDeletion: _isDeleting(e.value!));
    }
  }

  // Puts the properties [now] back to those that [change] kept.
  static void _restoreFormat(XmlElement now, XmlElement change) {
    final Set<String> kept = switch (now.name.local) {
      'rPr' => const <String>{'ins', 'del', 'moveFrom', 'moveTo'},
      'pPr' => const <String>{'rPr', 'sectPr'},
      'sectPr' => const <String>{'headerReference', 'footerReference'},
      'trPr' => const <String>{'ins', 'del'},
      'tcPr' => const <String>{'cellIns', 'cellDel', 'cellMerge'},
      _ => const <String>{},
    };
    final List<XmlNode> stays = <XmlNode>[
      for (final XmlElement e in now.childElements)
        if (e.name.namespaceUri == woNsW && kept.contains(e.name.local)) e.copy(),
    ];
    final XmlElement? before =
        change.childElements.where((XmlElement e) => e.name.local == now.name.local || _isProperties(e)).firstOrNull ??
            _childW(change, 'tblGrid');
    final List<XmlNode> old = <XmlNode>[
      for (final XmlElement e in before?.childElements ?? const <XmlElement>[])
        if (!kept.contains(e.name.local)) e.copy(),
    ];
    final bool first = now.name.local == 'rPr' || now.name.local == 'sectPr';
    now.children
      ..clear()
      ..addAll(first ? <XmlNode>[...stays, ...old] : <XmlNode>[...old, ...stays]);
    if (now.children.isEmpty && _isW(now, 'rPr')) now.parent?.children.remove(now);
  }

  // Leaves the content of [e] in its place in [parent].
  static void _unwrap(XmlElement parent, XmlElement e, {required bool deleted}) {
    if (deleted) {
      for (final XmlElement text in e.descendantElements.toList()) {
        final String? local = _isW(text, 'delText') ? 't' : _isW(text, 'delInstrText') ? 'instrText' : null;
        if (local == null) continue;
        final XmlElement now = _newW(text, local)
          ..attributes.addAll(text.attributes.map((XmlAttribute a) => a.copy()))
          ..children.addAll(text.children.map((XmlNode n) => n.copy()));
        final List<XmlNode> siblings = text.parent!.children;
        siblings[siblings.indexOf(text)] = now;
      }
    }
    final int at = parent.children.indexOf(e);
    final List<XmlNode> content = e.children.toList();
    e.children.clear();
    parent.children
      ..removeAt(at)
      ..insertAll(at, content);
  }

  // Removes [e] with its content from [parent], but not the ends of bookmarks
  // and comments that go on outside of it.
  static void _removeTracked(XmlElement parent, XmlElement e) {
    final Map<String, List<XmlElement>> ends = <String, List<XmlElement>>{};
    final Set<String> references = _commentReferencesIn(<XmlNode>[e]);
    for (final XmlElement mark in e.descendantElements) {
      if (!_isPlaceMark(mark) || !RegExp(r'(Start|End)$').hasMatch(mark.name.local)) continue;
      final String key = '${mark.name.local.replaceFirst(RegExp(r'(Start|End)$'), '')} ${_attrW(mark, 'id')}';
      (ends[key] ??= <XmlElement>[]).add(mark);
    }
    final List<XmlNode> stay = <XmlNode>[
      for (final List<XmlElement> marks in ends.values)
        if (marks.length == 1 && !(marks.single.name.local.startsWith('comment') && references.contains(_attrW(marks.single, 'id'))))
          marks.single.copy(),
    ];
    final XmlElement? p = _isW(parent, 'p') ? parent : _paragraphAround(parent);
    final int offset = p == null ? 0 : _offsetIn(p, e);
    final int at = parent.children.indexOf(e);
    parent.children
      ..removeAt(at)
      ..insertAll(at, stay);
    // links and other wrappers that are empty now
    XmlElement around = parent;
    while (around.name.namespaceUri == woNsW &&
        (_wrappers.contains(around.name.local) || const <String>{'del', 'moveFrom', 'fldSimple'}.contains(around.name.local)) &&
        around.childElements.every(_isProperties)) {
      final XmlElement outer = around.parent! as XmlElement;
      outer.children.remove(around);
      around = outer;
    }
    if (p == null) return;
    _removeEmptyComments(p, offset);
    if (references.isEmpty) return;
    // the rest of comments whose reference has gone
    for (final XmlNode sibling in p.parent?.children ?? <XmlNode>[p]) {
      if (sibling is XmlElement && _isW(sibling, 'p')) _removeCommentMarks(sibling, references);
    }
  }
}

bool _hasContent(XmlElement p) => p.childElements.any((XmlElement e) =>
    !_isProperties(e) &&
    !_isPlaceMark(e) &&
    (_lengthOf(e) > 0 ||
        e.name.namespaceUri != woNsW ||
        <XmlElement>[e, ...e.descendantElements].any((XmlElement d) => WoRevision._kindOf(d) != null)));

// The mark of [p] goes: joins it with the next paragraph.
void _joinWithNext(XmlElement p, {required bool byDeletion}) {
  final XmlNode? parentNode = p.parent;
  if (parentNode is! XmlElement) return;
  final List<XmlNode> siblings = parentNode.children;
  final int at = siblings.indexOf(p);
  int to = at + 1;
  while (to < siblings.length && _isPlaceMark(siblings[to])) {
    to++;
  }
  final XmlNode? next = to < siblings.length && !_isW(siblings[to], 'sectPr') ? siblings[to] : null;
  if (next == null || !_isW(next, 'p')) {
    // Before a table or at the end there is nothing to join with. An empty
    // paragraph goes if the text allows it: a cell ends with a paragraph, and
    // two tables would become one.
    final XmlNode? previous = siblings.take(at).where((XmlNode n) => !_isPlaceMark(n)).lastOrNull;
    final XmlElement? pPr = _childW(p, 'pPr');
    final bool needed = _hasContent(p) ||
        pPr != null && _childW(pPr, 'sectPr') != null ||
        (next == null ? previous == null || !_isW(previous, 'p') : previous != null && _isW(previous, 'tbl'));
    if (needed) return;
    final List<XmlNode> marks = _contentOf(p);
    siblings.removeAt(at);
    if (marks.isEmpty) return;
    next == null ? previous!.children.addAll(marks) : siblings.insertAll(at, marks);
    return;
  }
  final XmlElement second = next as XmlElement;
  final bool keepFirst = _hasContent(p) && (byDeletion || !_hasContent(second));
  final List<XmlNode> between = siblings.sublist(at + 1, to);
  siblings.removeRange(at + 1, to);
  if (keepFirst) {
    final XmlElement? pPr2 = _childW(second, 'pPr');
    final XmlElement? sectPr = pPr2 == null ? null : _childW(pPr2, 'sectPr');
    final XmlElement? rPr2 = pPr2 == null ? null : _childW(pPr2, 'rPr');
    final List<XmlElement> marks = <XmlElement>[
      for (final XmlElement e in rPr2?.childElements ?? const <XmlElement>[])
        if (WoRevision._kindOf(e) != null) e.copy(),
    ];
    XmlElement? pPr = _childW(p, 'pPr');
    if (pPr != null) _removeChildrenW(pPr, 'sectPr');
    if (sectPr != null || marks.isNotEmpty) {
      if (pPr == null) p.children.insert(0, pPr = _newW(p, 'pPr'));
      if (marks.isNotEmpty) _ensureChildW(pPr, 'rPr', _pPrOrder).children.insertAll(0, marks);
      if (sectPr != null) _insertOrdered(pPr, sectPr.copy(), 'sectPr', _pPrOrder);
    }
    p.children.addAll(<XmlNode>[...between, ..._contentOf(second)]);
    siblings.remove(second);
  } else {
    second.children.insertAll(_childW(second, 'pPr') == null ? 0 : second.children.indexOf(_childW(second, 'pPr')!) + 1,
        <XmlNode>[..._contentOf(p), ...between]);
    siblings.remove(p);
  }
}

// Takes the content out of the paragraph [p].
List<XmlNode> _contentOf(XmlElement p) {
  final List<XmlNode> result = <XmlNode>[
    for (final XmlNode n in p.children)
      if (!_isW(n, 'pPr')) n,
  ];
  result.forEach(p.children.remove);
  return result;
}
