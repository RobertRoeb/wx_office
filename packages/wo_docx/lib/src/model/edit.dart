// Editing operations on the text of a document: insert, delete, split and
// merge paragraphs, each with its exact inverse.

part of '../../wo_docx.dart';

/// A place in the text of a paragraph: [offset] in UTF-16 code units of
/// [WoParagraph.text], from 0 to its length.
typedef WoTextPoint = ({WoParagraph paragraph, int offset});

/// A change of the text of a document, applied with [WoDocument.apply].
///
/// | Edit | Does |
/// | --- | --- |
/// | [WoInsertText] | inserts text at a point, with the formatting of the text before it |
/// | [WoDeleteText] | deletes the text between two points; across paragraphs it merges them |
/// | [WoDeleteParagraphs] | deletes whole paragraphs with their ends |
/// | [WoSplitParagraph] | splits a paragraph in two (Enter) |
/// | [WoFormatText] | gives text character formatting (bold, font, colour, …) |
/// | [WoFormatParagraphs] | gives paragraphs paragraph formatting (alignment, indents, spacing, …) |
/// | [WoSetList] | puts paragraphs into a list (bullets, numbers) or takes them out |
/// | [WoSetParagraphStyle] | gives paragraphs a paragraph style (Heading 1, …) |
/// | [WoInsertFragment] | inserts formatted text copied with [WoDocumentFragments.copyFragment] |
/// | [WoInsertBreak] | inserts a page break or a section break |
/// | [WoSetPageSetup] | gives a section paper size, orientation, margins and columns |
/// | [WoContinueSection] | sets how a section follows the one before |
/// | [WoInsertHeaderFooter] | gives a section a header or footer of its own |
/// | [WoLinkHeaderFooter] | gives a section the header or footer of the one before again |
/// | [WoClearHeaderFooter] | removes the content of a header or footer |
/// | [WoSetEvenAndOddHeaders] | switches headers and footers of their own for even pages |
/// | [WoInsertField] | inserts a field (page number) |
/// | [WoAddComment], [WoReplyToComment], [WoSetCommentText] | adds a comment or an answer, changes its text |
/// | [WoResolveComment], [WoDeleteComment] | marks a comment as resolved, deletes it |
/// | [WoInsertNote] | inserts a footnote or endnote |
/// | [WoSetLink] | makes text a link, changes or removes one |
/// | [WoReplacePicture] | gives a picture another image |
/// | [WoPlacePicture] | makes a picture float, moves it, or puts it into the line |
/// | [WoResizePicture] | gives a picture another size |
/// | [WoOrderObject] | puts a floating object in front of or behind others |
/// | [WoInsertTable] | inserts a table |
/// | [WoEditTable] | inserts and deletes rows and columns, merges cells, … ([WoTableAction]) |
/// | [WoSplitCell] | splits a table cell |
/// | [WoSetColumnWidths] | sets the widths of the columns of a table |
/// | [WoFormatCells] | gives table cells background, borders and vertical alignment |
/// | [WoInsertTableOfContents] | inserts a table of contents |
/// | [WoUpdateTableOfContents] | makes the entries of a table of contents anew |
/// | [WoUpdateTocPageNumbers] | sets the page numbers of a table of contents |
/// | [WoRemoveTableOfContents] | removes a table of contents |
/// | [WoResolveChanges] | accepts or rejects tracked changes |
/// | [WoSetTracking] | switches the recording of changes on or off |
///
/// Edits change only the runs and paragraphs they concern: text (`w:t`),
/// runs (`w:r`) and paragraphs (`w:p`). Drawings, bookmarks, fields and
/// other content stay where they are, unless they are part of deleted text.
sealed class WoEdit {
  const WoEdit();
}

/// Inserts [text] at [offset] of [paragraph].
///
/// The text gets the formatting of the run of the character before it (of
/// the first run at the start of the paragraph; of the paragraph mark in a
/// paragraph without runs). `\t`, `\n`, `\f`, U+000E, U+2011 and U+00AD become a
/// tab, a line break, a page break, a non-breaking and a soft hyphen, as
/// with [WoRun.text]; [woObjectCharacter], `\r` and characters XML does not
/// allow are refused.
final class WoInsertText extends WoEdit {
  /// Creates the edit.
  const WoInsertText(this.paragraph, this.offset, this.text, {this.replaces = false});

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the text goes.
  final int offset;

  /// The text.
  final String text;

  /// Whether the text replaces what was just deleted there: with recorded
  /// changes it then goes behind that, not before it.
  final bool replaces;
}

/// Deletes the text from [start] to [end] (in either order).
///
/// Across paragraphs the first and the last paragraph are merged, and
/// everything between them (paragraphs, tables, …) is removed; both must be
/// in the same container (the body, the same table cell). The merged
/// paragraph keeps the properties of the first paragraph, but the section
/// break of the last one (`w:sectPr` in its properties), as the text before
/// it now ends there.
final class WoDeleteText extends WoEdit {
  /// Creates the edit.
  const WoDeleteText(this.start, this.end);

  /// One end of the text.
  final WoTextPoint start;

  /// The other end.
  final WoTextPoint end;
}

/// Deletes the paragraphs from [first] to [last] (in either order) with
/// their ends, and the tables between them. Other than with [WoDeleteText]
/// the paragraph before and the one after keep their formatting and their id.
///
/// Both must be in the same container. A paragraph with no other one directly
/// before or after it (in a table cell, between two tables) stays, empty.
/// A paragraph that ends a section is refused ([WoDocxException]).
final class WoDeleteParagraphs extends WoEdit {
  /// Creates the edit.
  const WoDeleteParagraphs(this.first, this.last);

  /// One end of the range.
  final WoParagraph first;

  /// The other end.
  final WoParagraph last;
}

/// Splits [paragraph] at [offset]: the text after it goes into a new
/// paragraph after it, with a new paragraph id and the same properties (a
/// section break moves to the new paragraph, which now ends the section).
/// Runs and hyperlinks that the point falls into are split too; a simple
/// field or content control there stays whole in the first paragraph.
final class WoSplitParagraph extends WoEdit {
  /// Creates the edit.
  const WoSplitParagraph(this.paragraph, this.offset);

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where it is split.
  final int offset;
}

/// The result of [WoDocument.apply]: an applied [edit] that can be undone
/// and done again, exactly.
///
/// The change keeps the nodes of the paragraphs as they were before and as
/// they are after the edit, and swaps them on [undo] and [redo]. Changes
/// must be undone in the reverse order in which they were applied (and
/// redone in the order of their undo), as an undo stack does.
///
/// ```dart
/// final WoChange change = document.apply(WoInsertText(paragraph, 5, 'abc'));
/// caret = change.caret;          // after "abc"
/// change.undo();                 // the paragraph as it was
/// caret = change.caret;          // where the text was inserted
/// change.redo();
/// ```
class WoChange {
  WoChange._(this.document, this.edit, this._parent, this._start, this._before, this._after,
      this._caretBefore, this._caretAfter,
      {WoTextPoint? fixedCaret, WoTextPoint? undoneCaret, Map<XmlElement, XmlElement>? moved, List<WoChange>? also})
      : _fixedCaret = fixedCaret,
        _also = also ?? const <WoChange>[],
        _undoneCaret = undoneCaret ?? fixedCaret,
        _moved = moved;

  /// The document.
  final WoDocument document;

  /// The edit that was applied.
  final WoEdit edit;

  final XmlElement _parent;
  // index of the first node of the changed range in the parent
  final int _start;
  // the nodes of the range before and after the edit
  final List<XmlNode> _before;
  final List<XmlNode> _after;
  // caret positions: index of the paragraph in the range, offset
  final (int, int) _caretBefore;
  final (int, int) _caretAfter;
  bool _undone = false;
  // the caret of a change outside the text (page setup: it stays) or in a
  // table: after the change, and when it is undone
  final WoTextPoint? _fixedCaret;
  final WoTextPoint? _undoneCaret;
  // the paragraphs of a table: before the change, after it
  final Map<XmlElement, XmlElement>? _moved;
  // changes at other places that belong to this one, made before it
  final List<WoChange> _also;
  // the same, made after it
  final List<WoChange> _then = <WoChange>[];

  /// Whether the change is undone.
  bool get isUndone => _undone;

  /// Where the caret goes in the current state: after the edit, after
  /// inserted text, at the place of deleted text, at the start of the new
  /// paragraph of a split; when undone, where the edit was made.
  WoTextPoint get caret {
    final WoTextPoint? fixed = _undone ? _undoneCaret : _fixedCaret;
    if (fixed != null) return fixed;
    final (int, int) c = _undone ? _caretBefore : _caretAfter;
    final List<XmlNode> nodes = _undone ? _before : _after;
    final List<XmlElement> paragraphs = <XmlElement>[
      for (final XmlNode node in nodes)
        if (_isW(node, 'p')) node as XmlElement,
    ];
    return (paragraph: WoParagraph._(document, paragraphs[c.$1]), offset: c.$2);
  }

  /// The paragraphs the change produced in the current state (one, or two
  /// after a split), for laying them out again.
  List<WoParagraph> get paragraphs => <WoParagraph>[
        for (final XmlNode node in _undone ? _before : _after)
          if (_isW(node, 'p')) WoParagraph._(document, node as XmlElement),
      ];

  /// The place [point], from before the change of a table, in the table as
  /// it is after it (the paragraphs of the table are new nodes). Null if the
  /// text is no longer there; [point] itself outside of the table.
  WoTextPoint? moved(WoTextPoint point) {
    final Map<XmlElement, XmlElement>? moved = _moved;
    if (moved == null || !moved.containsKey(point.paragraph._element)) return point;
    final XmlElement now = moved[point.paragraph._element]!;
    final bool there = _after.any((XmlNode n) => identical(n, now) || now.ancestors.any((XmlNode a) => identical(a, n)));
    return there ? (paragraph: WoParagraph._(document, now), offset: point.offset) : null;
  }

  /// Puts the paragraphs back as they were before the edit.
  void undo() {
    if (_undone) return;
    for (final WoChange change in _then.reversed) {
      change.undo();
    }
    _swap(_after, _before);
    for (final WoChange change in _also.reversed) {
      change.undo();
    }
    _undone = true;
  }

  /// Applies the edit again after [undo].
  void redo() {
    if (!_undone) return;
    for (final WoChange change in _also) {
      change.redo();
    }
    _swap(_before, _after);
    for (final WoChange change in _then) {
      change.redo();
    }
    _undone = false;
  }

  void _swap(List<XmlNode> out, List<XmlNode> into) {
    final List<XmlNode> children = _parent.children;
    for (int i = 0; i < out.length; i++) {
      assert(identical(children[_start], out[i]), 'changes undone out of order');
      children.removeAt(_start);
    }
    children.insertAll(_start, into);
    document._changed(_parent);
  }
}

extension on WoDocument {
  WoChange _apply(WoEdit edit) => switch (edit) {
        WoInsertText() => _insertText(edit),
        WoDeleteText() => _deleteText(edit),
        WoDeleteParagraphs() => _deleteParagraphs(edit),
        WoSplitParagraph() => _splitParagraph(edit),
        WoFormatText() => _formatText(edit),
        WoFormatParagraphs() => _formatParagraphs(edit),
        WoSetList() => _setList(edit),
        WoSetParagraphStyle() => _setParagraphStyle(edit),
        WoInsertFragment() => _insertFragment(edit),
        WoSetPageSetup() => _setPageSetup(edit),
        WoInsertBreak() => _insertBreak(edit),
        WoContinueSection() => _continueSection(edit),
        WoInsertHeaderFooter() => _insertHeaderFooter(edit),
        WoLinkHeaderFooter() => _linkHeaderFooter(edit),
        WoClearHeaderFooter() => _clearHeaderFooter(edit),
        WoSetEvenAndOddHeaders() => _setEvenAndOddHeaders(edit),
        WoInsertField() => _insertField(edit),
        WoSetLink() => _setLink(edit),
        WoReplacePicture() => _replacePicture(edit),
        WoPlacePicture() => _placePicture(edit),
        WoResizePicture() => _resizePicture(edit),
        WoOrderObject() => _orderObject(edit),
        WoInsertNote() => _insertNote(edit),
        WoAddComment() => _addComment(edit),
        WoReplyToComment() => _replyToComment(edit),
        WoSetCommentText() => _setCommentText(edit),
        WoResolveComment() => _resolveComment(edit),
        WoDeleteComment() => _deleteComment(edit),
        WoInsertTable() => _insertTable(edit),
        WoEditTable() => _editTable(edit),
        WoSplitCell() => _splitCell(edit),
        WoSetColumnWidths() => _setColumnWidths(edit),
        WoFormatCells() => _formatCells(edit),
        WoFormatTable() => _formatTable(edit),
        WoInsertTableOfContents() => _insertToc(edit),
        WoUpdateTableOfContents() => _updateToc(edit),
        WoUpdateTocPageNumbers() => _updateTocPageNumbers(edit),
        WoRemoveTableOfContents() => _removeToc(edit),
        WoResolveChanges() => _resolveChanges(edit),
        WoSetTracking() => _setTracking(edit),
        WoFitTextBox() => _fitTextBox(edit),
        WoAddCaption() => _addCaption(edit),
        WoUpdateCaptions() => _updateCaptions(edit),
      };

  // Lets [change] edit copies of the sibling nodes from [first] to [last]
  // (put in their place), and keeps the nodes before and after the edit
  // for undo and redo. [change] gets the copies, returns the paragraphs
  // after the edit (siblings, in order) and the caret positions before and
  // after (index of the paragraph, offset). [also]: changes made before it
  // that belong to it.
  WoChange _record(WoEdit edit, XmlElement first, XmlElement last,
      (List<XmlElement>, (int, int), (int, int)) Function(List<XmlElement> working) change,
      {List<WoChange>? also, WoTextPoint? fixedCaret, WoTextPoint? undoneCaret}) {
    final XmlNode? parentNode = first.parent;
    if (parentNode is! XmlElement || !identical(parentNode, last.parent)) {
      throw const WoDocxException('the paragraphs are not in the same container');
    }
    final XmlElement parent = parentNode;
    _editRoot = _rootOf(parent);
    final int start = parent.children.indexOf(first);
    final int end = parent.children.indexOf(last);
    if (start < 0 || end < start) throw const WoDocxException('the paragraphs are not in order');
    // the nodes before the edit are kept as they are; the edit works on
    // copies put in their place
    final List<XmlNode> before = parent.children.sublist(start, end + 1);
    final XmlNode? next = end + 1 < parent.children.length ? parent.children[end + 1] : null;
    final List<XmlNode> working = <XmlNode>[for (final XmlNode n in before) n.copy()];
    parent.children.removeRange(start, end + 1);
    parent.children.insertAll(start, working);
    final (List<XmlElement>, (int, int), (int, int)) result;
    try {
      result = change(<XmlElement>[
        for (final XmlNode n in working)
          if (_isW(n, 'p')) n as XmlElement,
      ]);
    } catch (_) {
      // whatever the edit left between start and the next node goes
      final int stop = next == null ? parent.children.length : parent.children.indexOf(next);
      parent.children.removeRange(start, stop);
      parent.children.insertAll(start, before);
      rethrow;
    }
    // the range now runs from the first to the last paragraph of the result
    final int newEnd = parent.children.indexOf(result.$1.last);
    final List<XmlNode> after = parent.children.sublist(start, newEnd + 1);
    _changed(parent);
    return WoChange._(this, edit, parent, start, before, after, result.$2, result.$3,
        also: also, fixedCaret: fixedCaret, undoneCaret: undoneCaret);
  }

  WoChange _insertText(WoInsertText edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    _checkText(edit.text);
    return _record(edit, p, p, (List<XmlElement> working) {
      _insertInto(working.first, edit.offset, edit.text, document: this);
      _recorder?.insertRange(working.first, edit.offset, edit.offset + edit.text.length, behind: edit.replaces);
      return (working, (0, edit.offset), (0, edit.offset + edit.text.length));
    });
  }

  WoChange _deleteText(WoDeleteText edit) {
    WoTextPoint a = edit.start;
    WoTextPoint b = edit.end;
    final XmlElement pa = a.paragraph._element;
    final XmlElement pb = b.paragraph._element;
    _checkOffset(pa, a.offset);
    _checkOffset(pb, b.offset);
    final XmlNode? parent = pa.parent;
    if (parent == null || !identical(parent, pb.parent)) {
      throw const WoDocxException('the paragraphs are not in the same container');
    }
    final int ia = parent.children.indexOf(pa);
    final int ib = parent.children.indexOf(pb);
    if (ib < ia || (ia == ib && b.offset < a.offset)) {
      final WoTextPoint t = a;
      a = b;
      b = t;
    }
    final int from = a.offset;
    final int to = b.offset;
    return _record(edit, a.paragraph._element, b.paragraph._element, (List<XmlElement> working) {
      final XmlElement first = working.first;
      if (_recorder case final _ChangeRecorder recorder) {
        final XmlNode container = first.parent!;
        recorder.deleteAcross(first, from, working.last, to);
        return (<XmlElement>[
          for (final XmlElement p in working)
            if (identical(p.parent, container)) p,
        ], (0, from), (0, from));
      }
      if (working.length == 1) {
        _deleteIn(first, from, to);
        _removeEmptyComments(first, from);
        return (working, (0, from), (0, from));
      }
      final XmlElement last = working.last;
      _deleteIn(first, from, _lengthOf(first));
      _deleteIn(last, 0, to);
      // the merged paragraph ends where the last one ended: its section
      // break (if any) moves to the first one, whose own break goes
      final XmlElement? pPr1 = _childW(first, 'pPr');
      if (pPr1 != null) _removeChildrenW(pPr1, 'sectPr');
      final XmlElement? pPrK = _childW(last, 'pPr');
      final XmlElement? sect = pPrK == null ? null : _childW(pPrK, 'sectPr');
      if (sect != null) {
        pPrK!.children.remove(sect);
        XmlElement? target = pPr1;
        if (target == null) {
          target = _newW(first, 'pPr');
          first.children.insert(0, target);
        }
        _insertOrdered(target, sect, 'sectPr', _pPrOrder);
      }
      // comments that begin or end in between go on with the rest
      final XmlElement container = first.parent! as XmlElement;
      final int i1 = container.children.indexOf(first);
      final int ik = container.children.indexOf(last);
      for (final XmlNode between in container.children.sublist(i1 + 1, ik)) {
        for (final XmlElement e in <XmlElement>[if (between is XmlElement) ...<XmlElement>[between, ...between.descendantElements]]) {
          if (!_isCommentMark(e)) continue;
          first.children.add(_isW(e, 'commentReference') ? _referenceRun(first, _attrW(e, 'id') ?? '') : e.copy());
        }
      }
      for (final XmlNode node in last.children.toList()) {
        if (_isW(node, 'pPr')) continue;
        last.children.remove(node);
        first.children.add(node);
      }
      // everything after the first paragraph up to the last one goes
      container.children.removeRange(i1 + 1, ik + 1);
      _removeEmptyComments(first, from);
      return (<XmlElement>[first], (0, from), (0, from));
    });
  }

  WoChange _deleteParagraphs(WoDeleteParagraphs edit) {
    final (WoTextPoint a, WoTextPoint b) =
        _orderedEnds((paragraph: edit.first, offset: 0), (paragraph: edit.last, offset: 0));
    final XmlElement first = a.paragraph._element;
    final XmlElement last = b.paragraph._element;
    final List<XmlNode> siblings = first.parent!.children;
    final int from = siblings.indexOf(first);
    final int to = siblings.indexOf(last);
    for (final XmlNode node in siblings.sublist(from, to + 1)) {
      final XmlElement? pPr = _isW(node, 'p') ? _childW(node as XmlElement, 'pPr') : null;
      if (pPr != null && _childW(pPr, 'sectPr') != null) {
        throw const WoDocxException('a paragraph that ends a section cannot be deleted');
      }
    }
    XmlElement? neighbour(int at, int step) {
      for (int i = at; i >= 0 && i < siblings.length; i += step) {
        final XmlNode node = siblings[i];
        if (node is XmlElement) return _isW(node, 'p') ? node : null;
      }
      return null;
    }

    final XmlElement? next = neighbour(to + 1, 1);
    final XmlElement? previous = next == null ? neighbour(from - 1, -1) : null;
    if (next == null && previous == null) {
      return _deleteText(WoDeleteText(a, (paragraph: b.paragraph, offset: _lengthOf(last))));
    }
    if (_recorder case final _ChangeRecorder recorder) {
      final XmlElement? before = previous ?? neighbour(from - 1, -1);
      return _record(edit, before ?? first, next ?? last, (List<XmlElement> working) {
        final XmlNode container = working.first.parent!;
        final List<XmlNode> blocks = container.children.sublist(
            container.children.indexOf(working.first) + (before == null ? 0 : 1),
            container.children.indexOf(working.last) + (next == null ? 1 : 0));
        blocks.forEach(recorder.deleteBlock);
        for (final XmlNode block in blocks.reversed) {
          if (_isW(block, 'p')) recorder.deleteMark(block as XmlElement);
        }
        final List<XmlElement> stay = <XmlElement>[
          for (final XmlElement p in working)
            if (identical(p.parent, container)) p,
        ];
        return (stay, (before == null ? 0 : 1, 0), (stay.length - 1, next == null ? _lengthOf(stay.last) : 0));
      });
    }
    return _record(edit, previous ?? first, next ?? last, (List<XmlElement> working) {
      final XmlElement stays = next == null ? working.first : working.last;
      final List<XmlNode> children = stays.parent!.children;
      final int start = next == null ? children.indexOf(stays) + 1 : children.indexOf(working.first);
      final int end = next == null ? children.indexOf(working.last) + 1 : children.indexOf(stays);
      final List<XmlNode> gone = children.sublist(start, end);
      children.removeRange(start, end);
      // comments that begin or end there go on with the rest
      final int offset = next == null ? _lengthOf(stays) : 0;
      int at = next == null ? stays.children.length : (_childW(stays, 'pPr') == null ? 0 : 1);
      for (final XmlNode node in gone) {
        if (node is! XmlElement) continue;
        for (final XmlElement e in node.descendantElements) {
          if (!_isCommentMark(e)) continue;
          stays.children.insert(
              at++, _isW(e, 'commentReference') ? _referenceRun(stays, _attrW(e, 'id') ?? '') : e.copy());
        }
      }
      _removeEmptyComments(stays, offset);
      return (<XmlElement>[stays], (next == null ? 1 : 0, 0), (0, offset));
    });
  }

  WoChange _splitParagraph(WoSplitParagraph edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    final String w14 = _ensureW14(_rootOf(p) ?? _root);
    final String id = newParaId();
    return _record(edit, p, p, (List<XmlElement> working) {
      final XmlElement q = working.first;
      final XmlElement second = _newW(q, 'p');
      second.attributes.add(XmlAttribute(XmlName.parse('$w14:paraId', namespaceUri: woNsW14), id));
      final XmlElement? pPr = _childW(q, 'pPr');
      if (pPr != null) {
        second.children.add(pPr.copy());
        // the section now ends with the second paragraph
        _removeChildrenW(pPr, 'sectPr');
      }
      _splitContent(q, edit.offset, second);
      // (what is tracked at the mark belongs to the second one)
      _recorder == null ? _dropMarks(q) : _recorder!.insertMark(q);
      final XmlElement container = q.parent! as XmlElement;
      container.children.insert(container.children.indexOf(q) + 1, second);
      return (<XmlElement>[q, second], (0, edit.offset), (1, 0));
    });
  }
}

// ------------------------------------------------------------ helpers
//
// The text length of an element follows [WoRun.text] and
// [WoParagraph.runs]: characters of runs, of the runs in hyperlinks, simple
// fields, smart tags, inserted revisions, custom XML, content controls.

const Set<String> _wrappers = <String>{
  'hyperlink', 'smartTag', 'ins', 'customXml', 'moveTo', 'dir', 'bdo', //
};

const Set<String> _oneCharacter = <String>{
  'tab', 'ptab', 'br', 'cr', 'noBreakHyphen', 'softHyphen', 'drawing', 'pict', 'object', 'sym', //
  'footnoteReference', 'endnoteReference', 'footnoteRef', 'endnoteRef', 'separator', 'continuationSeparator',
};

// The length of the text an element contributes: a paragraph or wrapper,
// a run, or a child of a run.
int _lengthOf(XmlNode node) {
  if (node is! XmlElement) return 0;
  if (node.name.namespaceUri != woNsW) {
    return node.name.local == 'AlternateContent' && node.parent != null && _isW(node.parent!, 'r') ? 1 : 0;
  }
  final String local = node.name.local;
  if (local == 't') return node.innerText.length;
  if (_oneCharacter.contains(local)) return 1;
  if (local == 'r' || local == 'p' || _wrappers.contains(local) || local == 'fldSimple' || local == 'sdtContent') {
    int sum = 0;
    for (final XmlElement child in node.childElements) {
      sum += _lengthOf(child);
    }
    return sum;
  }
  if (local == 'sdt') {
    final XmlElement? content = _childW(node, 'sdtContent');
    return content == null ? 0 : _lengthOf(content);
  }
  return 0;
}

// Properties of a paragraph, run or wrapper, which stay first.
bool _isProperties(XmlNode node) =>
    node is XmlElement && node.name.namespaceUri == woNsW && node.name.local.endsWith('Pr');

void _checkOffset(XmlElement paragraph, int offset) {
  final int length = _lengthOf(paragraph);
  if (offset < 0 || offset > length) {
    throw WoDocxException('offset $offset is outside the paragraph (0..$length)');
  }
}

void _checkText(String text) {
  for (final int rune in text.runes) {
    if (rune != 0x0c && rune != 0x0e && (!_isXmlChar(rune) || rune == 0x0d || rune == 0xfffc)) {
      throw WoDocxException('character U+${rune.toRadixString(16).padLeft(4, '0')} cannot be run text');
    }
  }
}

// The runs of [paragraph] with their start offsets.
List<(XmlElement, int)> _runsWithStarts(XmlElement paragraph) {
  final List<(XmlElement, int)> result = <(XmlElement, int)>[];
  int position = 0;
  for (final XmlElement run in WoParagraph._runElements(paragraph)) {
    result.add((run, position));
    position += _lengthOf(run);
  }
  return result;
}

// Inserts [text] at [offset] of the paragraph [p].
//
// With [document], text at the edge of a link goes beside it.
void _insertInto(XmlElement p, int offset, String text, {WoDocument? document}) {
  if (text.isEmpty) return;
  final List<(XmlElement, int)> runs = _runsWithStarts(p);
  // the run of the character before, else the first run with text at the
  // offset, else any run there
  (XmlElement, int)? target;
  for (final (XmlElement, int) r in runs) {
    final int length = _lengthOf(r.$1);
    if (length > 0 && r.$2 < offset && offset <= r.$2 + length) target = r;
  }
  if (target == null) {
    for (final (XmlElement, int) r in runs) {
      if (r.$2 == offset && _lengthOf(r.$1) > 0) {
        target = r;
        break;
      }
    }
  }
  if (target == null) {
    for (final (XmlElement, int) r in runs) {
      if (r.$2 == offset) {
        target = r;
        break;
      }
    }
  }
  if (target == null) {
    // no run: a new one with the formatting of deleted text there, else of the
    // paragraph mark
    final XmlElement run = _newW(p, 'r');
    final XmlElement? deleted = _formattingOfDeleted(p);
    final XmlElement? markProperties = _childW(deleted ?? _childW(p, 'pPr') ?? p, 'rPr');
    if (markProperties != null) {
      final XmlElement rPr = markProperties.copy();
      // revision marks of the paragraph mark are not formatting of the text
      rPr.children.removeWhere((XmlNode n) =>
          _isW(n, 'ins') || _isW(n, 'del') || _isW(n, 'moveFrom') || _isW(n, 'moveTo') || _isW(n, 'rPrChange'));
      run.children.add(rPr);
    }
    p.children.add(run);
    target = (run, offset);
  }
  if (_insertBesideField(p, target.$1, offset, text)) return;
  if (_insertBesideNote(target.$1, offset - target.$2, text)) return;
  if (_insertBesideLink(document, target.$1, target.$2, offset, text)) return;
  _insertIntoRun(target.$1, offset - target.$2, text);
}

// Text typed directly after or before a field does not become part of its
// result: it would be gone when the field is computed again. It gets a run
// of its own with the formatting of [run], in which it would go else.
bool _insertBesideField(XmlElement p, XmlElement run, int offset, String text) {
  final List<_OpenField> fields = _wholeFields(p);
  if (fields.isEmpty) return false;
  final Set<XmlElement> runs = Set<XmlElement>.identity()..add(run);
  _OpenField? field;
  bool after = true;
  for (final _OpenField f in fields) {
    if (f.end == offset && f.begin < offset && f.runs(p).any(runs.contains)) field ??= f;
  }
  if (field == null) {
    after = false;
    for (final _OpenField f in fields) {
      if (f.begin == offset && f.end! > offset && f.runs(p).any(runs.contains)) field ??= f;
    }
  }
  if (field == null) return false;
  final XmlElement beside = after ? field.endElement! : field.beginElement!;
  final XmlElement parent = beside.parent! as XmlElement;
  final XmlElement added = _shell(run);
  parent.children.insert(parent.children.indexOf(beside) + (after ? 1 : 0), added);
  _insertIntoRun(added, 0, text);
  return true;
}

// Inserts [text] at [offset] of [run].
void _insertIntoRun(XmlElement run, int offset, String text) {
  final List<XmlElement> nodes = _textNodes(run, text);
  final List<XmlNode> children = run.children;
  int index = 0;
  while (index < children.length && _isProperties(children[index])) {
    index++;
  }
  int position = 0;
  for (int i = index; i < children.length; i++) {
    final XmlNode child = children[i];
    final int length = _lengthOf(child);
    if (position + length <= offset) {
      position += length;
      index = i + 1;
      if (position == offset && length > 0) break;
      continue;
    }
    if (_isW(child, 't') && position < offset) {
      // inside a w:t: split it
      final XmlElement t = child as XmlElement;
      final String value = t.innerText;
      final int at = offset - position;
      t.innerText = value.substring(0, at);
      final XmlElement rest = _newW(run, 't')..innerText = value.substring(at);
      children.insertAll(i + 1, <XmlNode>[...nodes, rest]);
      _normalizeRun(run);
      return;
    }
    break;
  }
  children.insertAll(index, nodes);
  _normalizeRun(run);
}

// The children of a run for [text] (the reverse of [WoRun.text]).
List<XmlElement> _textNodes(XmlElement context, String text) {
  final List<XmlElement> result = <XmlElement>[];
  final StringBuffer pending = StringBuffer();
  void flush() {
    if (pending.isEmpty) return;
    result.add(_newW(context, 't')..innerText = pending.toString());
    pending.clear();
  }

  for (final int rune in text.runes) {
    final String? special = switch (rune) {
      0x09 => 'tab',
      0x0a => 'br',
      0x0c => 'page',
      0x0e => 'column',
      0x2011 => 'noBreakHyphen',
      0xad => 'softHyphen',
      _ => null,
    };
    if (special == null) {
      pending.writeCharCode(rune);
      continue;
    }
    flush();
    if (special == 'page' || special == 'column') {
      result.add(_newW(context, 'br')..attributes.add(_newAttrW(context, 'type', special)));
    } else {
      result.add(_newW(context, special));
    }
  }
  flush();
  return result;
}

// Joins neighbouring w:t of [run] and sets xml:space where spaces must be
// kept; removes empty w:t.
void _normalizeRun(XmlElement run) {
  final List<XmlNode> children = run.children;
  for (int i = 0; i < children.length; i++) {
    final XmlNode child = children[i];
    if (!_isW(child, 't')) continue;
    final XmlElement t = child as XmlElement;
    while (i + 1 < children.length && _isW(children[i + 1], 't')) {
      t.innerText = t.innerText + (children[i + 1] as XmlElement).innerText;
      children.removeAt(i + 1);
    }
    if (t.innerText.isEmpty) {
      children.removeAt(i);
      i--;
      continue;
    }
    final String value = t.innerText;
    final bool preserve = value.trim() != value || value.contains('  ');
    final bool has = t.getAttribute('xml:space') != null;
    if (preserve && !has) t.setAttribute('xml:space', 'preserve');
  }
}

// Deletes the text from [start] to [end] of the paragraph [p]. Runs that
// lose all their text are removed (and hyperlinks and the like that lose
// all their runs), but a paragraph keeps one run, for the formatting of
// what is typed next.
//
// A field whose whole result is deleted goes with it (its instruction would
// bring the result back).
void _deleteIn(XmlElement p, int start, int end) {
  if (end <= start) return;
  for (final _OpenField f in _wholeFields(p).reversed) {
    if (f.begin < start || f.end! > end || f.end == f.begin) continue;
    final List<XmlElement> runs = f.runs(p);
    final int length = runs.fold<int>(0, (int sum, XmlElement run) => sum + _lengthOf(run));
    if (length != f.end! - f.begin) continue; // other text in its runs
    final XmlElement model = _shell(f.resultRun ?? runs.last);
    final XmlElement parent = f.beginElement!.parent! as XmlElement;
    final int at = parent.children.indexOf(f.beginElement!);
    if (identical(f.beginElement, f.endElement)) {
      parent.children.remove(f.beginElement);
    } else {
      for (final XmlElement run in runs) {
        run.parent!.children.remove(run);
      }
    }
    if (WoParagraph._runElements(p).isEmpty) parent.children.insert(at, model);
    end -= length;
  }
  final List<(XmlElement, int)> runs = _runsWithStarts(p);
  final List<XmlElement> emptied = <XmlElement>[];
  for (final (XmlElement run, int at) in runs) {
    final int length = _lengthOf(run);
    if (length == 0 || at + length <= start || at >= end) continue;
    _deleteInRun(run, (start - at).clamp(0, length), (end - at).clamp(0, length));
    if (_lengthOf(run) == 0 && run.childElements.every(_isProperties)) emptied.add(run);
  }
  final int remaining = _runsWithStarts(p).length;
  for (int i = 0; i < emptied.length; i++) {
    if (remaining - i <= 1) break;
    XmlElement node = emptied[i];
    // up through wrappers that hold nothing else
    while (true) {
      final XmlElement parent = node.parent! as XmlElement;
      parent.children.remove(node);
      if (identical(parent, p) || !parent.childElements.every(_isProperties) || !_wrappers.contains(parent.name.local)) break;
      node = parent;
    }
  }
}

void _deleteInRun(XmlElement run, int start, int end) {
  final List<XmlNode> children = run.children;
  int position = 0;
  for (int i = 0; i < children.length; i++) {
    final XmlNode child = children[i];
    final int length = _lengthOf(child);
    final int from = position;
    position += length;
    if (length == 0 || from + length <= start || from >= end) continue;
    if (_isW(child, 't')) {
      final XmlElement t = child as XmlElement;
      final String value = t.innerText;
      final int a = (start - from).clamp(0, length);
      final int b = (end - from).clamp(0, length);
      t.innerText = value.substring(0, a) + value.substring(b);
    } else {
      children.removeAt(i);
      i--;
    }
  }
  _normalizeRun(run);
}

// Moves everything of [from] after [offset] into [to] (an empty element of
// the same kind; properties stay in [from]). Zero-length content at the
// offset stays in [from].
void _splitContent(XmlElement from, int offset, XmlElement to) {
  int position = 0;
  bool moving = false;
  for (final XmlNode node in from.children.toList()) {
    if (_isProperties(node)) continue;
    final int length = _lengthOf(node);
    if (!moving) {
      if (position >= offset && (length > 0 || _beginsField(node))) {
        moving = true;
      } else if (position + length <= offset) {
        position += length;
        continue;
      } else {
        // the offset falls inside the node
        final XmlElement? second = _splitElement(node as XmlElement, offset - position);
        if (second != null) to.children.add(second);
        position += length;
        moving = true;
        continue;
      }
    }
    from.children.remove(node);
    to.children.add(node);
  }
}

// Whether [node] is a run with the start of a field.
bool _beginsField(XmlNode node) =>
    _isW(node, 'r') &&
    (node as XmlElement).childElements.any((XmlElement e) => _isW(e, 'fldChar') && _attrW(e, 'fldCharType') == 'begin');

// Splits [element] at [offset] inside it: it keeps the part before, the
// part after is returned as a new element (with copies of its properties
// and attributes). Simple fields and content controls are not split (null).
XmlElement? _splitElement(XmlElement element, int offset) {
  if (element.name.namespaceUri != woNsW) return null;
  final String local = element.name.local;
  if (local == 'r') {
    final XmlElement second = _shell(element);
    final List<XmlNode> children = element.children;
    int position = 0;
    for (int i = 0; i < children.length; i++) {
      final XmlNode child = children[i];
      if (_isProperties(child)) continue;
      final int length = _lengthOf(child);
      if (position + length <= offset) {
        position += length;
        continue;
      }
      if (position < offset && _isW(child, 't')) {
        final XmlElement t = child as XmlElement;
        final String value = t.innerText;
        t.innerText = value.substring(0, offset - position);
        second.children.add(_newW(element, 't')..innerText = value.substring(offset - position));
        position += length;
        continue;
      }
      // everything from here on
      final List<XmlNode> rest = children.sublist(i);
      children.removeRange(i, children.length);
      second.children.addAll(rest);
      break;
    }
    _normalizeRun(element);
    _normalizeRun(second);
    return second;
  }
  if (_wrappers.contains(local)) {
    final XmlElement second = _shell(element);
    _splitContent(element, offset, second);
    return second;
  }
  return null;
}

// A copy of [element] with its attributes and properties, without content.
XmlElement _shell(XmlElement element) {
  final XmlElement copy = element.copy();
  copy.children.removeWhere((XmlNode node) => !_isProperties(node));
  return copy;
}
