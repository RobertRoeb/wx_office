// Links in the text: finding them, making, changing and removing them.

part of '../../wo_docx.dart';

/// A link in the text of a paragraph ([WoLinks.linksOf], [WoLinks.linkAt]): a
/// `w:hyperlink` or a `HYPERLINK` field, from [start] to [end].
///
/// It goes to [url] outside of the document, to the bookmark [anchor] in it,
/// or (with both) to a place in another document.
typedef WoLink = ({WoParagraph paragraph, int start, int end, String? url, String? anchor});

/// Makes the text from [start] to [end] of [paragraph] a link, to [url] (`https`,
/// `mailto`, …) or to [heading], a paragraph of the body, which gets a
/// bookmark if it has none. With neither the link is removed, and its text
/// stays.
///
/// [text], if given, takes the place of the text there first, with the
/// formatting of its first character; it is needed when [start] is [end].
/// Links that are there already are replaced; those that only begin or end in
/// the range keep the rest. The text gets the character style "Hyperlink"
/// (added with Word's definition if the document lacks it). Refused
/// ([WoDocxException]) if the range begins or ends in a content control.
///
/// ```dart
/// document.apply(WoSetLink(paragraph, 0, 6, url: 'https://dart.dev'));
/// ```
final class WoSetLink extends WoEdit {
  /// Creates the edit.
  const WoSetLink(this.paragraph, this.start, this.end, {this.url, this.heading, this.text});

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the link begins and ends.
  final int start;

  /// See [start].
  final int end;

  /// The address, null for a link into the document.
  final String? url;

  /// The paragraph the link goes to.
  final WoParagraph? heading;

  /// The new text of the link, null to keep it.
  final String? text;
}

/// Whether a click may open [url]: an address of the web, of mail or a phone
/// number. A document can come from anyone; `file:`, `javascript:` and the
/// like are not opened.
bool woIsSafeUrl(String url) =>
    const <String>{'http', 'https', 'mailto', 'tel', 'ftp'}.contains(Uri.tryParse(url.trim())?.scheme.toLowerCase());

const String _relHyperlink = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink';

// [url] as a valid URI, which Word asks for in a relationship (it refuses the
// file otherwise): what may not stand in one is encoded, the rest stays.
String _encodedUrl(String url) => url
    .trim()
    .replaceAll(RegExp(r'%(?![0-9A-Fa-f]{2})'), '%25')
    .replaceAllMapped(RegExp(r'''[^A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+'''), (Match m) => Uri.encodeComponent(m.group(0)!));

// The address and the bookmark in the instruction of a HYPERLINK field.
({String? url, String? anchor}) _hyperlinkField(String instruction) {
  String? url;
  String? anchor;
  final RegExp token = RegExp(r'\\([a-zA-Z])(?:\s+(?:"((?:[^"\\]|\\.)*)"|([^\s"\\]+)))?|"((?:[^"\\]|\\.)*)"|([^\s"\\]+)');
  String plain(String s) => s.replaceAllMapped(RegExp(r'\\(.)'), (Match m) => m.group(1)!);
  final String rest = instruction.trim().replaceFirst(RegExp(r'^HYPERLINK', caseSensitive: false), '');
  for (final RegExpMatch m in token.allMatches(rest)) {
    final String? option = m.group(1);
    if (option == null) {
      url ??= plain(m.group(4) ?? m.group(5)!);
    } else if (option.toLowerCase() == 'l') {
      anchor = plain(m.group(2) ?? m.group(3) ?? '');
    }
  }
  return (url: url, anchor: anchor);
}

/// The links of a document.
extension WoLinks on WoDocument {
  /// The links in [paragraph], in order.
  List<WoLink> linksOf(WoParagraph paragraph) {
    final List<WoLink> result = <WoLink>[];
    int offset = 0;
    List<WoRelationship>? relationships;
    void visit(XmlElement parent) {
      for (final XmlElement e in WoParagraph._inlineElements(parent)) {
        final int length = _lengthOf(e);
        if (_isW(e, 'hyperlink')) {
          final String? id = _attribute(e, 'id', woNsR)?.value;
          String? url;
          if (id != null) {
            relationships ??= package.relationshipsOf(partOf(paragraph));
            url = relationships!.where((WoRelationship r) => r.id == id).firstOrNull?.target;
          }
          if (length > 0) {
            result.add((paragraph: paragraph, start: offset, end: offset + length, url: url, anchor: _attrW(e, 'anchor')));
          }
          offset += length;
        } else if (_isW(e, 'r')) {
          offset += length;
        } else {
          visit(e);
        }
      }
    }

    visit(paragraph._element);
    for (final WoField f in paragraph.fields) {
      if (f.name != 'HYPERLINK' || f.end == f.start) continue;
      final ({String? url, String? anchor}) target = _hyperlinkField(f.instruction);
      result.add((paragraph: paragraph, start: f.start, end: f.end, url: target.url, anchor: target.anchor));
    }
    result.sort((WoLink a, WoLink b) => a.start.compareTo(b.start));
    return result;
  }

  /// The link at [point], also directly before or behind it; null if there is
  /// none.
  WoLink? linkAt(WoTextPoint point) {
    WoLink? result;
    for (final WoLink link in linksOf(point.paragraph)) {
      if (link.start <= point.offset && point.offset < link.end) return link;
      if (link.end == point.offset) result = link;
    }
    return result;
  }

  /// The headings of the body, for links to them: paragraphs with an outline
  /// level (1 to 9).
  List<({WoParagraph paragraph, int level})> get headings => <({WoParagraph paragraph, int level})>[
        for (final WoParagraph p in paragraphs)
          if (_headingLevelOf(p) case final int level when p.text.trim().isNotEmpty) (paragraph: p, level: level),
      ];

  int? _headingLevelOf(WoParagraph p) {
    final XmlElement? pPr = _childW(p._element, 'pPr');
    final int? direct = _int(_childValW(pPr, 'outlineLvl'));
    if (direct != null) return direct >= 0 && direct < 9 ? direct + 1 : null;
    final String? style = _childValW(pPr, 'pStyle');
    return style == null ? null : _outlineLevelOf(style);
  }

  /// The heading that the bookmark [anchor] is in, null if in none.
  WoParagraph? paragraphOfBookmark(String anchor) => _bookmarkPlaces()[anchor]?.paragraph;
}

extension on WoDocument {
  WoChange _setLink(WoSetLink edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.start);
    _checkOffset(p, edit.end);
    final String? text = edit.text;
    if (edit.end < edit.start) throw const WoDocxException('the end of the link is before its start');
    if (text == null ? edit.end == edit.start : text.isEmpty) throw const WoDocxException('a link needs text');
    if (text != null) _checkText(text);
    final String? url = edit.url;
    final WoParagraph? heading = edit.heading;
    if (url != null && (url.trim().isEmpty || heading != null)) throw const WoDocxException('a link needs one target');

    final String? id = url == null
        ? null
        : package.addRelationship(partOf(edit.paragraph), _relHyperlink, _encodedUrl(url), external: true);
    _editRoot = _rootOf(p);
    String? anchor;
    final List<WoChange> also = <WoChange>[];
    if (heading != null) {
      final (String name, WoChange? change) = _bookmarkFor(edit, heading);
      anchor = name;
      if (change != null) also.add(change);
    }
    final String? style = url == null && heading == null ? null : _tocStyle('Hyperlink', type: 'character');
    final String relationships = _declare(_rootOf(p) ?? _root, woNsR, 'r');
    try {
      return _record(edit, p, p, (List<XmlElement> working) {
        final XmlElement q = working.first;
        int end = edit.end;
        final XmlAttribute? tip = _unlink(q, edit.start, end);
        if (text != null) {
          end = edit.start + text.length;
          if (edit.start == edit.end) {
            _insertInto(q, edit.start, text);
          } else {
            _splitRunAt(q, edit.start);
            final XmlElement run = _runsWithStarts(q)
                .firstWhere(((XmlElement, int) r) => r.$2 == edit.start && _lengthOf(r.$1) > 0)
                .$1;
            _insertIntoRun(run, 0, text);
            final int old = end + edit.end - edit.start;
            _recorder == null ? _deleteIn(q, end, old) : _recorder!.deleteRange(q, end, old);
          }
        }
        if (style == null) {
          if (text != null) _recorder?.insertRange(q, edit.start, end);
          return (working, (0, edit.start), (0, end));
        }
        final XmlElement link = _newW(q, 'hyperlink');
        if (id != null) {
          link.attributes.add(XmlAttribute(XmlName.parse('$relationships:id', namespaceUri: woNsR), id));
        } else {
          link.attributes.add(_newAttrW(q, 'anchor', anchor!));
        }
        if (tip != null) link.attributes.add(_newAttrW(q, 'tooltip', tip.value));
        link.attributes.add(_newAttrW(q, 'history', '1'));
        _wrapRange(q, edit.start, end, link);
        for (final XmlElement run in WoParagraph._runElements(link)) {
          XmlElement? rPr = _childW(run, 'rPr');
          if (rPr == null) {
            rPr = _newW(run, 'rPr');
            run.children.insert(0, rPr);
          }
          _setAttrW(_ensureChildW(rPr, 'rStyle', _rPrOrder), 'val', style);
        }
        if (text != null) _recorder?.insertRange(q, edit.start, end);
        return (working, (0, edit.start), (0, end));
      }, also: also);
    } on Object {
      for (final WoChange change in also.reversed) {
        change.undo();
      }
      rethrow;
    }
  }

  // Takes the links off the text from [start] to [end] of [p], and their
  // style. Returns the screen tip of the first one.
  XmlAttribute? _unlink(XmlElement p, int start, int end) {
    if (end <= start) return null;
    XmlAttribute? tip;
    for (final _OpenField f in (_FieldReader().._read(p)).all) {
      if (f.end == null || f.name != 'HYPERLINK' || f.end! <= start || f.begin >= end) continue;
      _setLinkStyle(p, max(start, f.begin), min(end, f.end!));
      _unwrapField(p, f);
    }
    void visit(XmlElement parent, int offset) {
      int at = offset;
      for (final XmlElement e in WoParagraph._inlineElements(parent).toList()) {
        final int length = _lengthOf(e);
        if (_isW(e, 'hyperlink') && at < end && start < at + length) {
          tip ??= _attribute(e, 'tooltip');
          XmlElement link = e;
          final XmlElement holder = e.parent! as XmlElement;
          if (at < start) {
            _splitRunAt(p, start);
            link = _splitElement(e, start - at)!;
            holder.children.insert(holder.children.indexOf(e) + 1, link);
          }
          final int from = max(at, start);
          if (at + length > end) {
            _splitRunAt(p, end);
            holder.children.insert(holder.children.indexOf(link) + 1, _splitElement(link, end - from)!);
          }
          _setLinkStyle(p, from, min(end, at + length));
          final List<XmlNode> content = link.children.toList();
          link.children.clear();
          final int index = holder.children.indexOf(link);
          holder.children.removeAt(index);
          holder.children.insertAll(index, content);
        } else if (!_isW(e, 'r')) {
          visit(e, at);
        }
        at += length;
      }
    }

    visit(p, 0);
    return tip;
  }

  // Takes the style "Hyperlink" off the text from [start] to [end] of [p].
  void _setLinkStyle(XmlElement p, int start, int end) {
    _splitRunAt(p, end);
    _splitRunAt(p, start);
    for (final (XmlElement run, int at) in _runsWithStarts(p)) {
      if (at < start || at + _lengthOf(run) > end) continue;
      _dropLinkStyle(run);
    }
  }

  void _dropLinkStyle(XmlElement run) {
    final XmlElement? rPr = _childW(run, 'rPr');
    final String? id = _childValW(rPr, 'rStyle');
    if (id == null) return;
    final String name = (_childValW(formats._styles['character:$id'], 'name') ?? id).toLowerCase();
    if (name != 'hyperlink' && name != 'followedhyperlink') return;
    _removeChildrenW(rPr!, 'rStyle');
    if (rPr.children.isEmpty) run.children.remove(rPr);
  }

  // Replaces the field [f] of [p] by its result.
  static void _unwrapField(XmlElement p, _OpenField f) {
    if (identical(f.beginElement, f.endElement) && _isW(f.beginElement!, 'fldSimple')) {
      final XmlElement field = f.beginElement!;
      final XmlElement parent = field.parent! as XmlElement;
      final List<XmlNode> content = field.children.where((XmlNode n) => !_isW(n, 'fldData')).toList();
      field.children.clear();
      final int index = parent.children.indexOf(field);
      parent.children.removeAt(index);
      parent.children.insertAll(index, content);
      return;
    }
    int depth = 0;
    bool inResult = false;
    for (final XmlElement run in f.runs(p)) {
      for (final XmlElement e in run.childElements.toList()) {
        bool drop = depth > 0 && !inResult;
        if (_isW(e, 'fldChar')) {
          switch (_attrW(e, 'fldCharType')) {
            case 'begin':
              depth++;
              drop = !inResult;
            case 'separate' when depth == 1:
              inResult = drop = true;
            case 'end':
              if (--depth == 0) {
                drop = true;
                inResult = false;
              }
          }
        }
        if (drop && !_isProperties(e)) e.remove();
      }
      if (run.childElements.every(_isProperties)) run.remove();
    }
  }

  // Puts the text from [start] to [end] of the paragraph [p] into [wrapper].
  static void _wrapRange(XmlElement p, int start, int end, XmlElement wrapper) {
    for (final int offset in <int>[end, start]) {
      int at = 0;
      for (final XmlNode node in p.children.toList()) {
        final int length = _isProperties(node) ? 0 : _lengthOf(node);
        if (at < offset && offset < at + length) {
          final XmlElement? second = _splitElement(node as XmlElement, offset - at);
          if (second == null) throw const WoDocxException('the text is partly in a field or content control');
          p.children.insert(p.children.indexOf(node) + 1, second);
        }
        at += length;
      }
    }
    int first = -1;
    int last = -1;
    int at = 0;
    for (int i = 0; i < p.children.length; i++) {
      final int length = _isProperties(p.children[i]) ? 0 : _lengthOf(p.children[i]);
      if (length > 0 && at >= start && at < end) {
        if (first < 0) first = i;
        last = i;
      }
      at += length;
    }
    // a field at the edge comes with its marks
    int depth(int from, int to) {
      int result = 0;
      for (final XmlNode n in p.children.sublist(from, to)) {
        for (final XmlElement e in n is XmlElement ? n.descendantElements : const <XmlElement>[]) {
          if (_isW(e, 'fldChar')) {
            result += switch (_attrW(e, 'fldCharType')) { 'begin' => 1, 'end' => -1, _ => 0 };
          }
        }
      }
      return result;
    }

    bool marksOnly(XmlNode n) => _isW(n, 'r') && _lengthOf(n) == 0;
    while (depth(first, last + 1) < 0 && first > 0 && marksOnly(p.children[first - 1])) {
      first--;
    }
    while (depth(first, last + 1) > 0 && last + 1 < p.children.length && marksOnly(p.children[last + 1])) {
      last++;
    }
    while (depth(first, last + 1) < 0 && first > 0 && marksOnly(p.children[first - 1])) {
      first--;
    }
    if (depth(first, last + 1) != 0) throw const WoDocxException('the text is partly in a field');
    final List<XmlNode> content = p.children.sublist(first, last + 1);
    p.children.removeRange(first, last + 1);
    p.children.insert(first, wrapper);
    wrapper.children.addAll(content);
  }

  // The names of all bookmarks, and an id that none has.
  ({Set<String> names, int id}) _bookmarksInUse() {
    final Set<String> names = <String>{};
    int id = 0;
    for (final String part in storyParts) {
      for (final XmlElement e in package.xmlOf(part).rootElement.descendantElements) {
        if (!_isW(e, 'bookmarkStart')) continue;
        final String? name = _attrW(e, 'name');
        if (name != null) names.add(name);
        id = max(id, (_int(_attrW(e, 'id')) ?? 0) + 1);
      }
    }
    return (names: names, id: id);
  }

  // A bookmark around the text of [heading]: one that is there (Word's own
  // ones begin with `_Ref`), or a new one with its change.
  (String, WoChange?) _bookmarkFor(WoEdit edit, WoParagraph heading) {
    for (final MapEntry<String, WoTextPoint> e in _bookmarkPlaces().entries) {
      if (e.value.paragraph == heading && e.key.startsWith('_Ref')) return (e.key, null);
    }
    final ({Set<String> names, int id}) used = _bookmarksInUse();
    int number = 100000000 + _random.nextInt(800000000);
    while (used.names.contains('_Ref$number')) {
      number++;
    }
    final XmlElement p = heading._element;
    final int start = p.children.indexWhere((XmlNode n) => n is XmlElement && !_isProperties(n));
    if (start < 0) throw const WoDocxException('the heading is empty');
    final List<XmlNode> before = p.children.sublist(start);
    final List<XmlNode> after = <XmlNode>[
      _newW(p, 'bookmarkStart')
        ..attributes.addAll(<XmlAttribute>[_newAttrW(p, 'id', '${used.id}'), _newAttrW(p, 'name', '_Ref$number')]),
      ...before,
      _newW(p, 'bookmarkEnd')..attributes.add(_newAttrW(p, 'id', '${used.id}')),
    ];
    p.children.removeRange(start, p.children.length);
    p.children.addAll(after);
    _changed(p);
    return ('_Ref$number', WoChange._(this, edit, p, start, before, after, (0, 0), (0, 0)));
  }
}

// Text typed directly before or behind a link does not become part of it: it
// gets a run of its own beside it, without the look of the link.
bool _insertBesideLink(WoDocument? document, XmlElement run, int runStart, int offset, String text) {
  XmlElement? link;
  for (final XmlNode node in run.ancestors) {
    if (_isW(node, 'p')) break;
    if (_isW(node, 'hyperlink')) link = node as XmlElement;
  }
  if (link == null || document == null) return false;
  int before = 0;
  int length = 0;
  for (final XmlElement r in WoParagraph._runElements(link)) {
    if (identical(r, run)) before = length;
    length += _lengthOf(r);
  }
  final int start = runStart - before;
  final bool behind = offset == start + length;
  if (length == 0 || (!behind && offset != start)) return false;
  final XmlElement added = _shell(run);
  document._dropLinkStyle(added);
  final XmlElement parent = link.parent! as XmlElement;
  parent.children.insert(parent.children.indexOf(link) + (behind ? 1 : 0), added);
  _insertIntoRun(added, 0, text);
  return true;
}
