// Tracked changes: what was inserted, deleted or moved, by whom and when.

part of '../../wo_docx.dart';

/// What a [WoRevision] did.
enum WoRevisionKind {
  /// Something was inserted (`w:ins`).
  insertion,

  /// Something was deleted (`w:del`).
  deletion,

  /// Text was moved away from here (`w:moveFrom`): shown like a deletion.
  moveFrom,

  /// Text was moved here (`w:moveTo`): shown like an insertion.
  moveTo,
}

/// A tracked change, as the file names it: two are equal if they are the
/// same element.
class WoRevision {
  WoRevision._(this._element, this.kind);

  final XmlElement _element;

  /// What was done.
  final WoRevisionKind kind;

  /// The id (`w:id`), empty if there is none.
  String get id => _attrW(_element, 'id') ?? '';

  /// Who did it, empty if not known.
  String get author => _attrW(_element, 'author') ?? '';

  /// When it was done, null if not known. (Word writes the local time and
  /// marks it as UTC.)
  DateTime? get date {
    final DateTime? read = DateTime.tryParse(_attrW(_element, 'date') ?? '');
    return read == null ? null : DateTime(read.year, read.month, read.day, read.hour, read.minute, read.second);
  }

  /// Whether text was moved, not only inserted or deleted.
  bool get isMove => kind == WoRevisionKind.moveFrom || kind == WoRevisionKind.moveTo;

  static WoRevisionKind? _kindOf(XmlElement element) {
    if (element.name.namespaceUri != woNsW) return null;
    return switch (element.name.local) {
      'ins' => WoRevisionKind.insertion,
      'del' => WoRevisionKind.deletion,
      'moveFrom' => WoRevisionKind.moveFrom,
      'moveTo' => WoRevisionKind.moveTo,
      _ => null,
    };
  }

  // The marks in [properties] (of a paragraph mark or a table row).
  static WoTrackedMark _markIn(XmlElement? properties) {
    WoRevision? insertion;
    WoRevision? deletion;
    for (final XmlElement e in properties?.childElements ?? const <XmlElement>[]) {
      switch (_kindOf(e)) {
        case final WoRevisionKind k when k == WoRevisionKind.insertion || k == WoRevisionKind.moveTo:
          insertion ??= WoRevision._(e, k);
        case final WoRevisionKind k:
          deletion ??= WoRevision._(e, k);
        case null:
      }
    }
    return (insertion: insertion, deletion: deletion);
  }

  @override
  bool operator ==(Object other) => other is WoRevision && identical(other._element, _element);

  @override
  int get hashCode => identityHashCode(_element);

  @override
  String toString() => 'WoRevision(${kind.name}, $author)';
}

/// The tracked changes of something: by which it came, and by which it is to
/// go. Both, if somebody deleted what another one had inserted.
typedef WoTrackedMark = ({WoRevision? insertion, WoRevision? deletion});

/// A run with its tracked changes, see [WoTrackedChanges.trackedRuns].
///
/// [text] is the text of the run ([WoRun.text]), of a deleted one that which
/// was deleted. [formatChanged]: its formatting has been changed.
typedef WoTrackedRun = ({
  WoRun run,
  String text,
  WoRevision? insertion,
  WoRevision? deletion,
  bool formatChanged,
});

/// The tracked changes in a paragraph.
extension WoTrackedChanges on WoParagraph {
  /// The runs of the paragraph as [WoParagraph.runs], and between them those
  /// that are deleted. What is deleted is not part of [WoParagraph.text]: it
  /// takes no place in the offsets.
  List<WoTrackedRun> get trackedRuns {
    final List<WoTrackedRun> result = <WoTrackedRun>[];
    _addTracked(_element, null, null, result);
    return result;
  }

  void _addTracked(XmlElement parent, WoRevision? insertion, WoRevision? deletion, List<WoTrackedRun> result) {
    for (final XmlElement e in parent.childElements) {
      if (e.name.namespaceUri != woNsW) continue;
      switch (e.name.local) {
        case 'r':
          final WoRun run = WoRun._(document, e);
          final XmlElement? properties = _childW(e, 'rPr');
          result.add((
            run: run,
            text: deletion == null ? run.text : _deletedText(e),
            insertion: insertion,
            deletion: deletion,
            formatChanged: properties != null && _childW(properties, 'rPrChange') != null,
          ));
        case 'ins':
          _addTracked(e, WoRevision._(e, WoRevisionKind.insertion), deletion, result);
        case 'moveTo':
          _addTracked(e, WoRevision._(e, WoRevisionKind.moveTo), deletion, result);
        case 'del':
          _addTracked(e, insertion, WoRevision._(e, WoRevisionKind.deletion), result);
        case 'moveFrom':
          _addTracked(e, insertion, WoRevision._(e, WoRevisionKind.moveFrom), result);
        case 'hyperlink' || 'fldSimple' || 'smartTag' || 'customXml' || 'dir' || 'bdo':
          _addTracked(e, insertion, deletion, result);
        case 'sdt':
          final XmlElement? content = _childW(e, 'sdtContent');
          if (content != null) _addTracked(content, insertion, deletion, result);
      }
    }
  }

  static String _deletedText(XmlElement run) => <String>[
        for (final XmlElement e in run.childElements) _isW(e, 'delText') ? e.innerText : WoRun._textOfElement(e),
      ].join();

  /// The tracked changes of the paragraph mark: with an insertion the
  /// paragraph was split off here, with a deletion it is to be joined with
  /// the next one.
  WoTrackedMark get trackedMark {
    final XmlElement? properties = _childW(_element, 'pPr');
    return WoRevision._markIn(properties == null ? null : _childW(properties, 'rPr'));
  }

  /// Whether the formatting of the paragraph has been changed, or the table
  /// row it stands in was inserted or deleted.
  bool get hasTrackedFrame {
    final XmlElement? properties = _childW(_element, 'pPr');
    if (properties != null && _childW(properties, 'pPrChange') != null) return true;
    for (XmlNode? node = _element.parent; node != null; node = node.parent) {
      if (!_isW(node, 'tr')) continue;
      final WoTrackedMark row = WoRevision._markIn(_childW(node as XmlElement, 'trPr'));
      if (row.insertion != null || row.deletion != null) return true;
    }
    return false;
  }
}

/// The people whose changes a document tracks.
extension WoRevisionAuthors on WoDocument {
  /// The place of [author] among those with tracked changes, from 0: in the
  /// order in which they appear in the text, then as asked for. It stays the
  /// same as long as the document is open, for a colour of their own.
  int revisionAuthorIndex(String author) {
    List<String>? authors = _revisionAuthors;
    if (authors == null) {
      final Set<String> found = <String>{};
      for (final XmlElement e in _body.descendantElements) {
        if (WoRevision._kindOf(e) != null) found.add(_attrW(e, 'author') ?? '');
      }
      authors = _revisionAuthors = found.toList();
    }
    final int index = authors.indexOf(author);
    if (index >= 0) return index;
    authors.add(author);
    return authors.length - 1;
  }
}
