// Inserting footnotes and endnotes, and taking those out whose reference is
// deleted.

part of '../../wo_docx.dart';

/// Inserts a footnote or endnote at [offset] of [paragraph], a paragraph of the
/// body, with [text]: a reference in the text, and the note itself with its
/// number. The caret goes to the end of the note, whose text is edited like
/// any other.
///
/// Parts, styles and separators the document lacks are added with Word's
/// definitions; they stay after undo. When the reference is deleted (with
/// whatever edit), its note goes with it.
///
/// ```dart
/// final WoChange change = document.apply(WoInsertNote(paragraph, 5, WoNoteKind.footnote));
/// document.apply(WoInsertText(change.caret.paragraph, change.caret.offset, 'See chapter 2.'));
/// ```
final class WoInsertNote extends WoEdit {
  /// Creates the edit.
  const WoInsertNote(this.paragraph, this.offset, this.kind, {this.text = ''});

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the reference goes.
  final int offset;

  /// Footnote or endnote.
  final WoNoteKind kind;

  /// The text of the note.
  final String text;
}

/// Finding the note a paragraph is in.
extension WoNotePlaces on WoDocument {
  /// The note that [paragraph] is in, null for other text (also for the
  /// separators).
  WoNote? noteOf(WoParagraph paragraph) {
    XmlNode? node = paragraph._element.parent;
    while (node is XmlElement) {
      for (final WoNoteKind kind in WoNoteKind.values) {
        if (!_isW(node, kind.name)) continue;
        final String? type = _attrW(node, 'type');
        if (type != null && type != 'normal') return null;
        return identical(_readNotes().byId[(kind, _attrW(node, 'id') ?? '')], node) ? WoNote._(this, kind, node) : null;
      }
      node = node.parent;
    }
    return null;
  }

  /// The (first) reference to [note], null if there is none in the body.
  WoNoteReference? referenceTo(WoNote note) => noteReferences
      .where((WoNoteReference r) => r.kind == note.kind && r.id == note.id)
      .firstOrNull;
}

// The kind of note that [e] refers to, null for other elements.
WoNoteKind? _referenceKind(XmlNode e) => _isW(e, 'footnoteReference')
    ? WoNoteKind.footnote
    : _isW(e, 'endnoteReference')
        ? WoNoteKind.endnote
        : null;

Set<(WoNoteKind, String)> _referencesIn(Iterable<XmlNode> nodes) => <(WoNoteKind, String)>{
      for (final XmlNode n in nodes)
        if (n is XmlElement)
          for (final XmlElement e in <XmlElement>[n, ...n.descendantElements])
            if (_referenceKind(e) case final WoNoteKind kind) (kind, _attrW(e, 'id') ?? ''),
    };

// Text typed directly before or behind the reference to a note (or the number
// in the note) gets a run of its own, formatted like the text before it: it
// is not superscript.
bool _insertBesideNote(XmlElement run, int offset, String text) {
  final int length = _lengthOf(run);
  if (length == 0 && run.childElements.any((XmlElement e) => _isW(e, 'commentReference'))) {
    // the mark of a comment, in an empty paragraph
    final XmlElement added = _newW(run, 'r');
    run.parent!.children.insert(run.parent!.children.indexOf(run), added);
    _insertIntoRun(added, 0, text);
    return true;
  }
  if (length == 0 || offset != 0 && offset != length) return false;
  bool isMark(XmlNode e) => _referenceKind(e) != null || _isW(e, 'footnoteRef') || _isW(e, 'endnoteRef');
  if (!isMark(run.childElements.lastWhere((XmlElement e) => !_isProperties(e)))) return false;
  final XmlElement parent = run.parent! as XmlElement;
  final int at = parent.children.indexOf(run);
  final XmlNode? before = at > 0 ? parent.children[at - 1] : null;
  final XmlElement added;
  if (before != null && _isW(before, 'r') && !before.childElements.any(isMark)) {
    added = _shell(before as XmlElement);
  } else {
    added = _shell(run);
    if (_childW(added, 'rPr') case final XmlElement rPr) {
      _removeChildrenW(rPr, 'rStyle');
      _removeChildrenW(rPr, 'vertAlign');
      if (rPr.children.isEmpty) added.children.remove(rPr);
    }
  }
  parent.children.insert(offset == 0 ? at : at + 1, added);
  _insertIntoRun(added, 0, text);
  return true;
}

extension on WoDocument {
  WoChange _insertNote(WoInsertNote edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    if (edit.text.isNotEmpty) _checkText(edit.text);
    _checkNotePlace(p);
    final XmlElement root = _notesRoot(edit.kind);
    final String reference = _noteReferenceStyle(edit.kind);
    final String name = edit.kind == WoNoteKind.footnote ? 'Footnote Text' : 'Endnote Text';
    final String style = formats.paragraphStyleId(name) ?? _addBuiltInStyle(name);
    XmlElement marked(String local) => _newW(root, 'r')
      ..children.addAll(<XmlNode>[_newW(root, 'rPr')..children.add(_newW(root, 'rStyle', val: reference)), _newW(root, local)]);
    final XmlElement line = _newParagraph(root)
      ..children.addAll(<XmlNode>[
        _newW(root, 'pPr')..children.add(_newW(root, 'pStyle', val: style)),
        marked('${edit.kind.name}Ref'),
        _newW(root, 'r')..children.add(_textW(root, ' ')),
      ]);
    final (String id, WoChange added) = _addNote(edit, edit.kind, _newW(root, edit.kind.name)..children.add(line));
    if (edit.text.isNotEmpty) _insertInto(line, 2, edit.text);
    try {
      return _record(edit, p, p, (List<XmlElement> working) {
        final XmlElement q = working.first;
        // a character of its own that the reference takes the place of
        _insertInto(q, edit.offset, '*', document: this);
        _splitRunAt(q, edit.offset + 1);
        _splitRunAt(q, edit.offset);
        final XmlElement run = _runsWithStarts(q)
            .firstWhere(((XmlElement, int) r) => r.$2 == edit.offset && _lengthOf(r.$1) > 0)
            .$1;
        run.children
          ..clear()
          ..addAll(<XmlNode>[
            _newW(q, 'rPr')..children.add(_newW(q, 'rStyle', val: reference)),
            _newW(q, '${edit.kind.name}Reference')..attributes.add(_newAttrW(q, 'id', id)),
          ]);
        _recorder?.insertRuns(<XmlElement>[run]);
        return (working, (0, edit.offset), (0, edit.offset + 1));
      },
          also: <WoChange>[added],
          fixedCaret: (paragraph: WoParagraph._(this, line), offset: _lengthOf(line)),
          undoneCaret: (paragraph: edit.paragraph, offset: edit.offset));
    } on Object {
      added.undo();
      rethrow;
    }
  }

  // Notes are only possible in the body, not in its text boxes.
  void _checkNotePlace(XmlElement p) {
    if (_partOf(p) != mainPart || p.ancestors.any((XmlNode n) => _isW(n, 'txbxContent'))) {
      throw const WoDocxException('notes are only possible in the body text');
    }
  }

  // Adds the note [note] with a new id, which it returns.
  (String, WoChange) _addNote(WoEdit edit, WoNoteKind kind, XmlElement note) {
    final XmlElement root = _notesRoot(kind);
    int id = 1;
    for (final XmlElement e in _childrenW(root, kind.name)) {
      id = max(id, (_int(_attrW(e, 'id')) ?? 0) + 1);
    }
    _setAttrW(note, 'id', null);
    note.attributes.insert(0, _newAttrW(root, 'id', '$id'));
    final int at = root.children.length;
    root.children.add(note);
    _changed(root);
    return ('$id', WoChange._(this, edit, root, at, const <XmlNode>[], <XmlNode>[note], (0, 0), (0, 0)));
  }

  // The root of the part with the notes of [kind], made with its separators if
  // there is none.
  XmlElement _notesRoot(WoNoteKind kind) {
    String? part = _notesPart(kind);
    if (part == null) {
      final String name = '${kind.name}s';
      part = 'word/$name.xml';
      for (int n = 1; package.hasPart(part!); n++) {
        part = 'word/$name$n.xml';
      }
      String separator(String type, int id) => '<w:${kind.name} w:type="$type" w:id="$id"><w:p><w:pPr>'
          '<w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:$type/></w:r></w:p></w:${kind.name}>';
      package.addPart(
          part,
          utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
              '<w:$name xmlns:w="$woNsW" xmlns:r="$woNsR">${separator('separator', -1)}'
              '${separator('continuationSeparator', 0)}</w:$name>'),
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.$name+xml');
      package.addRelationship(mainPart, kind == WoNoteKind.footnote ? _relFootnotes : _relEndnotes, part);
      // the settings name the separators
      final XmlElement settings = _settingsRoot();
      final String local = kind == WoNoteKind.footnote ? 'footnotePr' : 'endnotePr';
      final XmlElement pr = _ensureChildW(settings, local, _settingsOrder);
      _removeChildrenW(pr, kind.name);
      for (final int id in <int>[-1, 0]) {
        pr.children.add(_newW(settings, kind.name)..attributes.add(_newAttrW(settings, 'id', '$id')));
      }
      _changed(settings);
    }
    return package.xmlOf(part).rootElement;
  }

  // The character style of references and numbers of notes.
  String _noteReferenceStyle(WoNoteKind kind) => _characterStyle(
      kind == WoNoteKind.footnote ? 'footnote reference' : 'endnote reference',
      id: kind == WoNoteKind.footnote ? 'FootnoteReference' : 'EndnoteReference',
      rPr: '<w:vertAlign w:val="superscript"/>');

  // Takes out the notes whose references [change] has deleted: they would
  // stay in the file unseen.
  void _dropNotes(WoChange change) {
    final Set<(WoNoteKind, String)> gone = <(WoNoteKind, String)>{};
    for (final WoChange c in <WoChange>[change, ...change._also]) {
      if (identical(_rootOf(c._parent), _root)) gone.addAll(_referencesIn(c._before));
    }
    if (gone.isEmpty) return;
    gone.removeAll(_referencesIn(change._after));
    if (gone.isEmpty) return;
    gone.removeAll(_referencesIn(<XmlNode>[_root]));
    for (final (WoNoteKind, String) key in gone) {
      final XmlElement? note = _readNotes().byId[key];
      final String? type = _attrW(note, 'type');
      if (note == null || type != null && type != 'normal') continue;
      final XmlElement root = note.parent! as XmlElement;
      final int at = root.children.indexOf(note);
      root.children.removeAt(at);
      _changed(root);
      change._then.add(WoChange._(this, change.edit, root, at, <XmlNode>[note], const <XmlNode>[], (0, 0), (0, 0)));
    }
  }
}
