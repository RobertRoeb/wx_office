// Comments: reading, adding, answering, resolving and deleting them.

part of '../../wo_docx.dart';

const String _nsW15 = 'http://schemas.microsoft.com/office/word/2012/wordml';
const String _relComments = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments';
const String _relCommentsExtended = 'http://schemas.microsoft.com/office/2011/relationships/commentsExtended';

/// Who writes a comment.
typedef WoCommentAuthor = ({String name, String initials});

/// One comment (`w:comment`): a remark on a part of the text, or the answer to
/// one.
class WoComment {
  WoComment._(this.document, this._element);

  /// The document.
  final WoDocument document;
  final XmlElement _element;

  /// The id, which the marks in the text name.
  String get id => _attrW(_element, 'id') ?? '';

  /// Who wrote it, empty if not known.
  String get author => _attrW(_element, 'author') ?? '';

  /// When it was written, null if not known. (Word writes the local time and
  /// marks it as UTC.)
  DateTime? get date {
    final DateTime? read = DateTime.tryParse(_attrW(_element, 'date') ?? '');
    return read == null ? null : DateTime(read.year, read.month, read.day, read.hour, read.minute, read.second);
  }

  /// The paragraphs of its text.
  Iterable<WoParagraph> get paragraphs sync* {
    for (final XmlElement e in _element.descendantElements) {
      if (_isW(e, 'p')) yield WoParagraph._(document, e);
    }
  }

  /// Its text, paragraphs separated by `\n`.
  String get text => paragraphs.map((WoParagraph p) => p.text).join('\n');

  @override
  bool operator ==(Object other) => other is WoComment && identical(other._element, _element);

  @override
  int get hashCode => identityHashCode(_element);
}

/// A comment with its answers, and the text it is about: from [start] to
/// [end], which are the same if the text has been deleted.
typedef WoCommentThread = ({
  WoComment comment,
  List<WoComment> replies,
  bool isResolved,
  WoTextPoint start,
  WoTextPoint end,
});

/// Adds a comment on the body text from [start] to [end]. The change's caret is
/// at [end].
///
/// ```dart
/// document.apply(WoAddComment((paragraph: p, offset: 0), (paragraph: p, offset: 4), 'Really?',
///     author: (name: 'Ada', initials: 'A'), date: DateTime.now()));
/// ```
final class WoAddComment extends WoEdit {
  /// Creates the edit.
  const WoAddComment(this.start, this.end, this.text, {required this.author, required this.date});

  /// The text the comment is about; [start] is before [end].
  final WoTextPoint start;
  final WoTextPoint end;

  /// The text of the comment, with `\n` between paragraphs.
  final String text;

  /// Who writes it, and when.
  final WoCommentAuthor author;
  final DateTime date;
}

/// Adds an answer to the thread of the comment [id].
final class WoReplyToComment extends WoEdit {
  /// Creates the edit.
  const WoReplyToComment(this.id, this.text, {required this.author, required this.date});

  /// The comment.
  final String id;

  /// The text of the answer, with `\n` between paragraphs.
  final String text;

  /// Who writes it, and when.
  final WoCommentAuthor author;
  final DateTime date;
}

/// Replaces the text of the comment or answer [id].
final class WoSetCommentText extends WoEdit {
  /// Creates the edit.
  const WoSetCommentText(this.id, this.text);

  /// The comment.
  final String id;

  /// The text, with `\n` between paragraphs.
  final String text;
}

/// Marks the thread of the comment [id] as resolved, or opens it again.
final class WoResolveComment extends WoEdit {
  /// Creates the edit.
  const WoResolveComment(this.id, {this.resolved = true});

  /// The comment.
  final String id;

  /// Whether it is resolved.
  final bool resolved;
}

/// Deletes the comment [id] with its answers, or an answer alone.
final class WoDeleteComment extends WoEdit {
  /// Creates the edit.
  const WoDeleteComment(this.id);

  /// The comment.
  final String id;
}

/// Reading the comments of a document.
extension WoComments on WoDocument {
  /// Whether there are comments; quicker than [commentThreads].
  bool get hasComments {
    final XmlElement? root = _commentsRootOrNull;
    return root != null && _childW(root, 'comment') != null;
  }

  /// The comments of the body text with their answers, in the order of the
  /// text. Comments without a place in the text are left out.
  List<WoCommentThread> get commentThreads {
    if (!hasComments) return const <WoCommentThread>[];
    final Map<String, XmlElement> comments = <String, XmlElement>{
      for (final XmlElement e in _childrenW(_commentsRootOrNull!, 'comment')) _attrW(e, 'id') ?? '': e,
    };
    final Map<String, String> parents = _commentParents();
    final Map<String, _CommentPlace> places = _commentPlaces();
    final Map<String, List<WoComment>> replies = <String, List<WoComment>>{};
    for (final MapEntry<String, XmlElement> e in comments.entries) {
      final String? parent = parents[e.key];
      if (parent != null) (replies[parent] ??= <WoComment>[]).add(WoComment._(this, e.value));
    }
    return <WoCommentThread>[
      for (final MapEntry<String, _CommentPlace> e in places.entries)
        if (comments[e.key] case final XmlElement comment when !parents.containsKey(e.key))
          (
            comment: WoComment._(this, comment),
            replies: replies[e.key] ?? const <WoComment>[],
            isResolved: _isResolved(comment),
            start: e.value.start ?? e.value.end!,
            end: e.value.end!,
          ),
    ];
  }

  /// The thread that the comment [id] begins or is an answer in, null if
  /// there is none.
  WoCommentThread? commentThread(String id) {
    final String root = _commentParents()[id] ?? id;
    return commentThreads.where((WoCommentThread t) => t.comment.id == root).firstOrNull;
  }
}

// Where a comment is in the text; `end` is set for all with a place.
class _CommentPlace {
  WoTextPoint? start;
  WoTextPoint? end;
}

const Set<String> _commentMarks = <String>{'commentRangeStart', 'commentRangeEnd', 'commentReference'};

bool _isCommentMark(XmlNode e) => e is XmlElement && e.name.namespaceUri == woNsW && _commentMarks.contains(e.name.local);

XmlElement? _paragraphAround(XmlNode node) {
  for (final XmlNode a in node.ancestors) {
    if (_isW(a, 'p')) return a as XmlElement;
  }
  return null;
}

void _insertBefore(XmlNode node, XmlNode added) {
  final List<XmlNode> siblings = node.parent!.children;
  siblings.insert(siblings.indexOf(node), added);
}

// The text before [node] in the paragraph [p] around it.
int _offsetIn(XmlElement p, XmlNode node) {
  int result = 0;
  XmlNode at = node;
  while (!identical(at, p)) {
    final XmlNode parent = at.parent!;
    for (final XmlNode sibling in parent.children) {
      if (identical(sibling, at)) break;
      result += _lengthOf(sibling);
    }
    at = parent;
  }
  return result;
}

extension on WoDocument {
  XmlElement? get _commentsRootOrNull {
    final String? part = package.partOfType(mainPart, _relComments);
    return part == null ? null : package.xmlOf(part).rootElement;
  }

  XmlElement? get _extendedRootOrNull {
    final String? part = package.partOfType(mainPart, _relCommentsExtended);
    return part == null ? null : package.xmlOf(part).rootElement;
  }

  Iterable<XmlElement> get _extended =>
      _extendedRootOrNull?.childElements.where((XmlElement e) => e.name.local == 'commentEx') ?? const <XmlElement>[];

  // The id by which `w15:commentEx` names a comment: that of its last
  // paragraph.
  String? _commentParaId(XmlElement comment) {
    final XmlElement? last = comment.descendantElements.where((XmlElement e) => _isW(e, 'p')).lastOrNull;
    return last == null ? null : _attribute(last, 'paraId', woNsW14)?.value;
  }

  bool _isResolved(XmlElement comment) {
    final XmlElement? extended = _extendedOf(comment);
    return extended != null && const <String>{'1', 'true'}.contains(_attribute(extended, 'done', _nsW15)?.value);
  }

  XmlElement? _extendedOf(XmlElement comment) {
    final String? id = _commentParaId(comment);
    if (id == null) return null;
    return _extended.where((XmlElement e) => _attribute(e, 'paraId', _nsW15)?.value == id).firstOrNull;
  }

  // The first comment of the thread for each answer, by their ids.
  Map<String, String> _commentParents() {
    final Map<String, String> ids = <String, String>{};
    for (final XmlElement e in _childrenW(_commentsRootOrNull ?? _root, 'comment')) {
      final String? id = _commentParaId(e);
      if (id != null) ids[id] = _attrW(e, 'id') ?? '';
    }
    final Map<String, String> result = <String, String>{};
    for (final XmlElement e in _extended) {
      final String? child = ids[_attribute(e, 'paraId', _nsW15)?.value];
      final String? parent = ids[_attribute(e, 'paraIdParent', _nsW15)?.value];
      if (child != null && parent != null && child != parent) result[child] = parent;
    }
    // (Word knows only one level)
    for (final String id in result.keys.toList()) {
      String root = result[id]!;
      for (int i = 0; i < 10 && result.containsKey(root); i++) {
        root = result[root]!;
      }
      result[id] = root;
    }
    return result;
  }

  Map<String, _CommentPlace> _commentPlaces() {
    final Map<String, _CommentPlace> result = <String, _CommentPlace>{};
    // started between paragraphs: at the start of the next one
    final List<_CommentPlace> waiting = <_CommentPlace>[];
    XmlElement? last;
    void walk(XmlElement parent) {
      for (final XmlElement e in parent.childElements) {
        if (e.name.local == 'Fallback' && e.name.namespaceUri == woNsMc) continue;
        if (_isW(e, 'p')) {
          last = e;
          for (final _CommentPlace place in waiting) {
            place.start = (paragraph: WoParagraph._(this, e), offset: 0);
          }
          waiting.clear();
        }
        if (!_isCommentMark(e)) {
          walk(e);
          continue;
        }
        final XmlElement? p = _paragraphAround(e);
        final WoTextPoint? point = p != null
            ? (paragraph: WoParagraph._(this, p), offset: _offsetIn(p, e))
            : last == null ? null : (paragraph: WoParagraph._(this, last!), offset: _lengthOf(last!));
        final _CommentPlace place = result[_attrW(e, 'id') ?? ''] ??= _CommentPlace();
        switch (e.name.local) {
          case 'commentRangeStart' when p == null:
            waiting.add(place);
          case 'commentRangeStart':
            place.start = point;
          case 'commentRangeEnd':
            place.end = point;
          default:
            place.end ??= point;
        }
      }
    }

    walk(_root);
    return result..removeWhere((String id, _CommentPlace place) => place.end == null);
  }

  // The root of the part [type] with the comments, or what Word added about
  // them, made if there is none.
  XmlElement _commentPart(String type, String name, String xml, String contentType) {
    String? part = package.partOfType(mainPart, type);
    if (part == null) {
      part = 'word/$name.xml';
      for (int n = 1; package.hasPart(part!); n++) {
        part = 'word/$name$n.xml';
      }
      package.addPart(part, utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n$xml'),
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.$contentType+xml');
      package.addRelationship(mainPart, type, part);
    }
    return package.xmlOf(part).rootElement;
  }

  XmlElement _commentsRoot() => _commentPart(
      _relComments, 'comments', '<w:comments xmlns:w="$woNsW" xmlns:r="$woNsR"/>', 'comments');

  XmlElement _extendedRoot() => _commentPart(
      _relCommentsExtended,
      'commentsExtended',
      '<w15:commentsEx xmlns:mc="$woNsMc" xmlns:w15="$_nsW15" mc:Ignorable="w15"/>',
      'commentsExtended');

  WoChange _appendTo(WoEdit edit, XmlElement root, XmlElement element) {
    final int at = root.children.length;
    root.children.add(element);
    _changed(root);
    return WoChange._(this, edit, root, at, const <XmlNode>[], <XmlNode>[element], (0, 0), (0, 0));
  }

  WoChange _exchange(WoEdit edit, XmlElement old, XmlElement? now) {
    final XmlElement parent = old.parent! as XmlElement;
    final int at = parent.children.indexOf(old);
    parent.children.removeAt(at);
    if (now != null) parent.children.insert(at, now);
    _changed(parent);
    return WoChange._(this, edit, parent, at, <XmlNode>[old], <XmlNode>[?now], (0, 0), (0, 0));
  }

  XmlElement _newExtended(XmlElement root, String paraId, {String? parent, bool done = false}) {
    final String w15 = _declare(root, _nsW15, 'w15');
    XmlAttribute attribute(String local, String value) =>
        XmlAttribute(XmlName.parse('$w15:$local', namespaceUri: _nsW15), value);
    return XmlElement.tag('$w15:commentEx', namespaceUri: _nsW15)
      ..attributes.addAll(<XmlAttribute>[
        attribute('paraId', paraId),
        if (parent != null) attribute('paraIdParent', parent),
        attribute('done', done ? '1' : '0'),
      ]);
  }

  // The paragraphs of a comment with [text]; the last one with [paraId].
  List<XmlElement> _commentText(XmlElement root, String text, {String? paraId}) {
    _checkText(text.replaceAll('\n', ''));
    final String style = formats._styleIdByName('paragraph', 'annotation text') ?? _addBuiltInStyle('Annotation Text');
    final String mark = _commentMarkStyle();
    final List<XmlElement> result = <XmlElement>[
      for (final String line in text.split('\n'))
        _newParagraph(root)
          ..children.addAll(<XmlNode>[
            _newW(root, 'pPr')..children.add(_newW(root, 'pStyle', val: style)),
            _newW(root, 'r')..children.addAll(_textNodes(root, line)),
          ]),
    ];
    result.first.children.insert(
        1,
        _newW(root, 'r')
          ..children.addAll(<XmlNode>[
            _newW(root, 'rPr')..children.add(_newW(root, 'rStyle', val: mark)),
            _newW(root, 'annotationRef'),
          ]));
    if (paraId != null) _attribute(result.last, 'paraId', woNsW14)!.value = paraId;
    return result;
  }

  String _commentMarkStyle() => _characterStyle('annotation reference',
      id: 'CommentReference', rPr: '<w:sz w:val="16"/><w:szCs w:val="16"/>');

  // Adds a comment to the comments part, an answer to that with the paragraph
  // id [parent]; returns its id and the changes.
  (String, List<WoChange>) _newComment(WoEdit edit, String text, WoCommentAuthor author, DateTime date,
      {String? parent}) {
    _checkText(author.name);
    _checkText(author.initials);
    final XmlElement root = _commentsRoot();
    // (marks without a comment may be left in the text)
    int id = 0;
    for (final XmlElement e in <XmlElement>[...root.childElements, ..._root.descendantElements.where(_isCommentMark)]) {
      id = max(id, (_int(_attrW(e, 'id')) ?? -1) + 1);
    }
    final XmlElement comment = _newW(root, 'comment');
    final DateTime local = date.toLocal();
    comment.attributes.addAll(<XmlAttribute>[
      _newAttrW(root, 'id', '$id'),
      _newAttrW(root, 'author', author.name),
      _newAttrW(root, 'date', '${local.toIso8601String().split('.').first}Z'),
      _newAttrW(root, 'initials', author.initials),
    ]);
    comment.children.addAll(_commentText(root, text));
    final XmlElement extended = _extendedRoot();
    return (
      '$id',
      <WoChange>[
        _appendTo(edit, root, comment),
        _appendTo(edit, extended, _newExtended(extended, _commentParaId(comment)!, parent: parent)),
      ],
    );
  }

  XmlElement _commentElement(String id) =>
      _childrenW(_commentsRootOrNull ?? _root, 'comment').where((XmlElement e) => _attrW(e, 'id') == id).firstOrNull ??
      (throw WoDocxException('there is no comment $id'));

  XmlElement _rangeMark(XmlElement context, String local, String id) =>
      _newW(context, local)..attributes.add(_newAttrW(context, 'id', id));

  XmlElement _referenceRun(XmlElement context, String id) => _newW(context, 'r')
    ..children.addAll(<XmlNode>[
      _newW(context, 'rPr')..children.add(_newW(context, 'rStyle', val: _commentMarkStyle())),
      _rangeMark(context, 'commentReference', id),
    ]);

  // Takes [changes] back if [body], which makes the last one, fails.
  WoChange _withOthers(List<WoChange> changes, WoChange Function() body) {
    try {
      return body();
    } on Object {
      for (final WoChange change in changes.reversed) {
        change.undo();
      }
      rethrow;
    }
  }

  WoChange _addComment(WoAddComment edit) {
    final XmlElement first = edit.start.paragraph._element;
    final XmlElement last = edit.end.paragraph._element;
    for (final WoTextPoint point in <WoTextPoint>[edit.start, edit.end]) {
      _checkOffset(point.paragraph._element, point.offset);
      _checkNotePlace(point.paragraph._element);
    }
    if (identical(first, last) && edit.end.offset < edit.start.offset) {
      throw const WoDocxException('the text of a comment ends before it starts');
    }
    final (String id, List<WoChange> also) = _newComment(edit, edit.text, edit.author, edit.date);
    void start(XmlElement q) => _insertStart(q, edit.start.offset, _rangeMark(q, 'commentRangeStart', id));
    return _withOthers(also, () {
      if (!identical(first, last)) {
        also.add(_record(edit, first, first, (List<XmlElement> working) {
          start(working.first);
          return (working, (0, edit.start.offset), (0, edit.start.offset));
        }));
      }
      return _record(edit, last, last, also: also, (List<XmlElement> working) {
        final XmlElement q = working.first;
        // (the end first: at the same place it is behind the start)
        _insertEnd(q, edit.end.offset, <XmlNode>[_rangeMark(q, 'commentRangeEnd', id), _referenceRun(q, id)]);
        if (identical(first, last)) start(q);
        return (working, (0, edit.end.offset), (0, edit.end.offset));
      });
    });
  }

  // Inserts [mark] before the character at [offset], or at the end of the text
  // but before the marks there.
  void _insertStart(XmlElement p, int offset, XmlNode mark) {
    _splitRunAt(p, offset);
    for (final (XmlElement run, int at) in _runsWithStarts(p)) {
      if (at < offset || _lengthOf(run) == 0) continue;
      _insertBefore(_besideWrapper(run), mark);
      return;
    }
    XmlNode? end;
    for (final XmlNode child in p.children.reversed) {
      if (_isProperties(child) || _lengthOf(child) > 0) break;
      end = child;
    }
    end == null ? p.children.add(mark) : _insertBefore(end, mark);
  }

  // Inserts [marks] behind the character before [offset], or at the start.
  void _insertEnd(XmlElement p, int offset, List<XmlNode> marks) {
    _splitRunAt(p, offset);
    XmlElement? before;
    for (final (XmlElement run, int at) in _runsWithStarts(p)) {
      final int length = _lengthOf(run);
      if (length > 0 && at + length <= offset) before = run;
    }
    if (before == null) {
      int at = 0;
      while (at < p.children.length && _isProperties(p.children[at])) {
        at++;
      }
      p.children.insertAll(at, marks);
      return;
    }
    final XmlElement node = _besideWrapper(before, end: true);
    final XmlNode parent = node.parent!;
    parent.children.insertAll(parent.children.indexOf(node) + 1, marks);
  }

  // The link or other wrapper that [run] begins (or ends), else the run.
  XmlElement _besideWrapper(XmlElement run, {bool end = false}) {
    XmlElement node = run;
    while (true) {
      final XmlElement parent = node.parent! as XmlElement;
      if (_isW(parent, 'p') || parent.name.namespaceUri != woNsW || !_wrappers.contains(parent.name.local)) return node;
      final Iterable<XmlElement> siblings = parent.childElements.where((XmlElement e) => !_isProperties(e));
      if (!identical(end ? siblings.last : siblings.first, node)) return node;
      node = parent;
    }
  }

  WoChange _replyToComment(WoReplyToComment edit) {
    final String root = _commentParents()[edit.id] ?? edit.id;
    final XmlElement comment = _commentElement(root);
    final XmlElement reference = _markOf('commentReference', root);
    final XmlElement p = _paragraphAround(reference)!;
    final List<WoChange> also = <WoChange>[];
    // Word gives a comment an id of its own only with its first answer
    String? parent = _commentParaId(comment);
    if (parent == null) {
      final XmlElement now = comment.copy();
      final XmlElement? line = now.descendantElements.where((XmlElement e) => _isW(e, 'p')).lastOrNull;
      if (line == null) throw WoDocxException('the comment $root has no text');
      final String w14 = _ensureW14(_commentsRoot());
      line.attributes.add(XmlAttribute(XmlName.parse('$w14:paraId', namespaceUri: woNsW14), parent = newParaId()));
      also.add(_exchange(edit, comment, now));
    }
    return _withOthers(also, () {
      if (!_extended.any((XmlElement e) => _attribute(e, 'paraId', _nsW15)?.value == parent)) {
        final XmlElement extended = _extendedRoot();
        also.add(_appendTo(edit, extended, _newExtended(extended, parent!)));
      }
      final (String id, List<WoChange> added) = _newComment(edit, edit.text, edit.author, edit.date, parent: parent);
      also.addAll(added);
      // the marks beside those of the comment, as Word does it
      final XmlElement? start = _root.descendantElements
          .where((XmlElement e) => _isW(e, 'commentRangeStart') && _attrW(e, 'id') == root)
          .firstOrNull;
      final XmlElement? startP = start == null ? null : _paragraphAround(start);
      void addStart(XmlElement q) {
        final XmlElement mark = q.descendantElements
            .firstWhere((XmlElement e) => _isW(e, 'commentRangeStart') && _attrW(e, 'id') == root);
        mark.parent!.children.insert(mark.parent!.children.indexOf(mark) + 1, _rangeMark(q, 'commentRangeStart', id));
      }

      if (startP != null && !identical(startP, p)) {
        also.add(_record(edit, startP, startP, (List<XmlElement> working) {
          addStart(working.first);
          return (working, (0, 0), (0, 0));
        }));
      }
      final int offset = _offsetIn(p, reference);
      return _record(edit, p, p, also: also, (List<XmlElement> working) {
        final XmlElement q = working.first;
        final XmlElement mark =
            q.descendantElements.firstWhere((XmlElement e) => _isW(e, 'commentReference') && _attrW(e, 'id') == root);
        XmlNode run = mark.parent!;
        final List<XmlNode> siblings = run.parent!.children;
        // behind the answers before
        for (int i = siblings.indexOf(run) + 1; i < siblings.length; i++) {
          final XmlNode n = siblings[i];
          if (_isW(n, 'commentRangeEnd')) continue;
          if (!_isW(n, 'r') || !n.childElements.any((XmlElement e) => _isW(e, 'commentReference'))) break;
          run = n;
        }
        siblings.insertAll(siblings.indexOf(run) + 1, <XmlNode>[
          if (startP != null) _rangeMark(q, 'commentRangeEnd', id),
          _referenceRun(q, id),
        ]);
        if (identical(startP, p)) addStart(q);
        return (working, (0, offset), (0, offset));
      });
    });
  }

  XmlElement _markOf(String local, String id) =>
      _root.descendantElements.where((XmlElement e) => _isW(e, local) && _attrW(e, 'id') == id).firstOrNull ??
      (throw WoDocxException('the comment $id has no place in the text'));

  // The place of the comment [id], for the caret.
  WoTextPoint _caretOfComment(String id) {
    final XmlElement mark = _markOf('commentReference', _commentParents()[id] ?? id);
    final XmlElement p = _paragraphAround(mark)!;
    return (paragraph: WoParagraph._(this, p), offset: _offsetIn(p, mark));
  }

  WoChange _setCommentText(WoSetCommentText edit) {
    final XmlElement old = _commentElement(edit.id);
    final WoTextPoint caret = _caretOfComment(edit.id);
    final XmlElement now = old.copy();
    now.children
      ..clear()
      ..addAll(_commentText(_commentsRoot(), edit.text, paraId: _commentParaId(old)));
    final WoChange change = _exchange(edit, old, now);
    return WoChange._(this, edit, change._parent, change._start, change._before, change._after, (0, 0), (0, 0),
        fixedCaret: caret);
  }

  WoChange _resolveComment(WoResolveComment edit) {
    final String root = _commentParents()[edit.id] ?? edit.id;
    final XmlElement comment = _commentElement(root);
    final WoTextPoint caret = _caretOfComment(root);
    final List<WoChange> also = <WoChange>[];
    String? paraId = _commentParaId(comment);
    if (paraId == null) {
      final XmlElement now = comment.copy();
      final XmlElement? line = now.descendantElements.where((XmlElement e) => _isW(e, 'p')).lastOrNull;
      if (line == null) throw WoDocxException('the comment $root has no text');
      final String w14 = _ensureW14(_commentsRoot());
      line.attributes.add(XmlAttribute(XmlName.parse('$w14:paraId', namespaceUri: woNsW14), paraId = newParaId()));
      also.add(_exchange(edit, comment, now));
    }
    final XmlElement extended = _extendedRoot();
    final XmlElement? old = _extended.where((XmlElement e) => _attribute(e, 'paraId', _nsW15)?.value == paraId).firstOrNull;
    final XmlElement now = _newExtended(extended, paraId, done: edit.resolved);
    final WoChange change = old == null ? _appendTo(edit, extended, now) : _exchange(edit, old, now);
    return WoChange._(this, edit, change._parent, change._start, change._before, change._after, (0, 0), (0, 0),
        also: also, fixedCaret: caret);
  }

  WoChange _deleteComment(WoDeleteComment edit) {
    _commentElement(edit.id);
    final Map<String, String> parents = _commentParents();
    final Set<String> ids = <String>{
      edit.id,
      for (final MapEntry<String, String> e in parents.entries)
        if (e.value == edit.id) e.key,
    };
    final XmlElement own = _paragraphAround(_markOf('commentReference', edit.id))!;
    final Set<XmlElement> paragraphs = <XmlElement>{};
    final List<XmlElement> between = <XmlElement>[];
    for (final XmlElement e in _root.descendantElements) {
      if (!_isCommentMark(e) || !ids.contains(_attrW(e, 'id'))) continue;
      final XmlElement? p = _paragraphAround(e);
      p == null ? between.add(e) : paragraphs.add(p);
    }
    paragraphs.remove(own);
    // (its comments go with the references, see _dropComments)
    final List<WoChange> also = <WoChange>[for (final XmlElement e in between) _exchange(edit, e, null)];
    return _withOthers(also, () {
      for (final XmlElement p in paragraphs) {
        also.add(_record(edit, p, p, (List<XmlElement> working) {
          _removeCommentMarks(working.first, ids);
          return (working, (0, 0), (0, 0));
        }));
      }
      final int offset = _offsetIn(own, _markOf('commentReference', edit.id));
      return _record(edit, own, own, also: also, (List<XmlElement> working) {
        _removeCommentMarks(working.first, ids);
        return (working, (0, offset), (0, offset));
      });
    });
  }

  // Takes out the comments whose references [change] has deleted, with their
  // answers.
  void _dropComments(WoChange change) {
    final XmlElement? root = _commentsRootOrNull;
    if (root == null) return;
    final Set<String> gone = <String>{};
    for (final WoChange c in <WoChange>[change, ...change._also]) {
      if (identical(_rootOf(c._parent), _root)) gone.addAll(_commentReferencesIn(c._before));
    }
    if (gone.isEmpty) return;
    gone.removeAll(_commentReferencesIn(change._after));
    if (gone.isEmpty) return;
    gone.removeAll(_commentReferencesIn(<XmlNode>[_root]));
    if (gone.isEmpty) return;
    for (final MapEntry<String, String> e in _commentParents().entries) {
      if (gone.contains(e.value)) gone.add(e.key);
    }
    for (final XmlElement comment in _childrenW(root, 'comment').toList()) {
      if (!gone.contains(_attrW(comment, 'id'))) continue;
      final XmlElement? extended = _extendedOf(comment);
      if (extended != null) change._then.add(_exchange(change.edit, extended, null));
      change._then.add(_exchange(change.edit, comment, null));
    }
  }
}

Set<String> _commentReferencesIn(Iterable<XmlNode> nodes) => <String>{
      for (final XmlNode n in nodes)
        if (n is XmlElement)
          for (final XmlElement e in n.descendantElements)
            if (_isW(e, 'commentReference')) _attrW(e, 'id') ?? '',
    };

// Takes the marks of the comments [ids] out of [p].
void _removeCommentMarks(XmlElement p, Set<String> ids) {
  for (final XmlElement e in p.descendantElements.toList()) {
    if (!_isCommentMark(e) || !ids.contains(_attrW(e, 'id'))) continue;
    final XmlNode parent = e.parent!;
    parent.children.remove(e);
    if (_isW(parent, 'r') && parent.childElements.every(_isProperties)) parent.parent?.children.remove(parent);
  }
}

// After text has been deleted at [offset] of [p]: comments on nothing but
// that text go, too.
void _removeEmptyComments(XmlElement p, int offset) {
  final Map<String, int> starts = <String, int>{};
  final Set<String> empty = <String>{};
  for (final XmlElement e in p.descendantElements) {
    if (!_isCommentMark(e) || _paragraphAround(e) != p) continue;
    final String id = _attrW(e, 'id') ?? '';
    if (_isW(e, 'commentRangeStart')) starts[id] = _offsetIn(p, e);
    if (_isW(e, 'commentRangeEnd') && starts[id] == offset && _offsetIn(p, e) == offset) empty.add(id);
  }
  if (empty.isNotEmpty) _removeCommentMarks(p, empty);
}
