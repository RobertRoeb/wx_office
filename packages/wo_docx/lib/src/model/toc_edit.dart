// Making, updating and removing tables of contents.

part of '../../wo_docx.dart';

/// Inserts a table of contents at [offset] of [paragraph], as Word's
/// gallery does: a content control with a [title] (style "TOC Heading"; null
/// for none), the entries and an empty paragraph. In the middle of a
/// paragraph the paragraph is split.
///
/// [instruction] says what is listed ([WoTocOptions]), [pageText] gives the
/// page numbers; where it knows none, `1` is shown. The numbers are right
/// only after the pages have been laid out again: see
/// [WoUpdateTocPageNumbers], and `woInsertTableOfContents` of `wo_layout`,
/// which does all of it.
///
/// - An entry has the paragraph style "TOC 1" to "TOC 9", added with
///   Word's definition if missing, and the text of the heading with its
///   number, without the formatting that it has from its style, without
///   colour, underline and size, and without objects and notes.
/// - Every heading listed gets a bookmark `_Toc…`, if it has none yet. (Word
///   makes new ones each time.) Its paragraph stays the same.
///
/// The caret goes to the first entry.
final class WoInsertTableOfContents extends WoEdit {
  /// Creates the edit.
  const WoInsertTableOfContents(this.paragraph, this.offset,
      {required this.instruction, this.title, this.pageText, this.emptyText = woNoTocEntries});

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the table goes.
  final int offset;

  /// The instruction of the field, see [WoTocOptions.instruction].
  final String instruction;

  /// The title above the table, or null.
  final String? title;

  /// The page numbers.
  final WoPageTextOf? pageText;

  /// What the table shows without headings.
  final String emptyText;
}

/// The text of a table of contents without entries.
const String woNoTocEntries = 'No table of contents entries found.';

/// Makes the entries of [table] anew (see [WoInsertTableOfContents]), with
/// the page numbers of [pageText]. Formatting given to the old entries is
/// lost, as in Word. A table whose options are not supported
/// ([WoTocOptions.isSupported]) is refused.
final class WoUpdateTableOfContents extends WoEdit {
  /// Creates the edit.
  const WoUpdateTableOfContents(this.table, {this.pageText, this.emptyText = woNoTocEntries, this.caret});

  /// The table.
  final WoTableOfContents table;

  /// The page numbers.
  final WoPageTextOf? pageText;

  /// What the table shows without headings.
  final String emptyText;

  /// Where the caret is; it stays there, or goes to the first entry if it
  /// is in the table.
  final WoTextPoint? caret;
}

/// Sets the page numbers of [table] to those of [pageText]; the entries stay
/// as they are. A number whose heading or page is not known is left alone.
final class WoUpdateTocPageNumbers extends WoEdit {
  /// Creates the edit.
  const WoUpdateTocPageNumbers(this.table, this.pageText, {this.caret});

  /// The table.
  final WoTableOfContents table;

  /// The page numbers.
  final WoPageTextOf pageText;

  /// Where the caret is; it stays there.
  final WoTextPoint? caret;
}

/// Removes [table], with its content control and title. The bookmarks of the
/// headings stay, other references may use them.
final class WoRemoveTableOfContents extends WoEdit {
  /// Creates the edit.
  const WoRemoveTableOfContents(this.table, {this.caret});

  /// The table.
  final WoTableOfContents table;

  /// Where the caret is; it stays there unless it is in the table.
  final WoTextPoint? caret;
}

extension on WoDocument {
  // ---- edits

  WoChange _insertToc(WoInsertTableOfContents edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    final XmlNode? parentNode = p.parent;
    if (parentNode is! XmlElement) throw const WoDocxException('the paragraph is not in the document');
    if (!identical(_rootOf(p), _root)) throw const WoDocxException('a table of contents belongs into the body');
    if (tableOfContentsAt(edit.paragraph) != null) throw const WoDocxException('there is a table of contents already');
    if (!WoTocOptions.parse(edit.instruction).isSupported) throw WoDocxException('not supported: ${edit.instruction}');
    final XmlElement parent = parentNode;
    _editRoot = _root;
    final int start = parent.children.indexOf(p);
    final List<XmlNode> before = <XmlNode>[];
    final List<XmlNode> nodes = <XmlNode>[];
    final XmlElement control = _newW(parent, 'sdt');
    if (edit.offset == 0) {
      nodes.add(control);
    } else {
      // split as Enter does; the first part keeps the paragraph id
      final XmlElement first = p.copy();
      before.add(p);
      parent.children[start] = first;
      final XmlElement second = _newParagraph(first);
      final XmlElement? pPr = _childW(first, 'pPr');
      if (pPr != null) {
        second.children.add(pPr.copy());
        _removeChildrenW(pPr, 'sectPr');
      }
      _splitContent(first, edit.offset, second);
      parent.children.insert(start + 1, second);
      nodes.addAll(<XmlNode>[first, control, second]);
    }
    parent.children.insert(edit.offset == 0 ? start : start + 1, control);

    final XmlElement content = _newW(control, 'sdtContent');
    final XmlElement properties = _newW(control, 'sdtPr');
    control.children.addAll(<XmlNode>[properties, content]);
    properties.children.add(_newW(control, 'id', val: '${1 + _random.nextInt(0x7ffffffe)}'));
    final XmlElement kind = _newW(control, 'docPartObj');
    properties.children.add(kind);
    kind.children.addAll(<XmlNode>[
      _newW(control, 'docPartGallery', val: 'Table of Contents'),
      _newW(control, 'docPartUnique'),
    ]);
    final String? title = edit.title;
    if (title != null) {
      final XmlElement line = _newParagraph(content);
      line.children.add(_newW(line, 'pPr')..children.add(_newW(line, 'pStyle', val: _tocStyle('TOC Heading'))));
      content.children.add(line);
      _insertInto(line, 0, title);
    }
    // an empty field, which is then updated
    final XmlElement field = _newParagraph(content);
    content.children.add(field);
    XmlElement run(XmlElement e) => _newW(field, 'r')..children.add(e);
    XmlElement mark(String type) =>
        run(_newW(field, 'fldChar')..attributes.add(_newAttrW(field, 'fldCharType', type)));
    field.children.addAll(<XmlNode>[
      mark('begin'),
      run(_newW(field, 'instrText')
        ..setAttribute('xml:space', 'preserve')
        ..innerText = ' ${edit.instruction} '),
      mark('separate'),
      mark('end'),
    ]);
    final WoTableOfContents table = tablesOfContents.firstWhere((WoTableOfContents t) => identical(t._first, field));
    final (List<XmlNode> entries, List<WoChange> bookmarks) = _tocContent(edit, table, edit.pageText, edit.emptyText);
    content.children.removeLast();
    content.children.addAll(entries);
    _changed(parent);
    return WoChange._(this, edit, parent, start, before, nodes, (0, 0), (0, 0),
        fixedCaret: (paragraph: WoParagraph._(this, entries.whereType<XmlElement>().first), offset: 0),
        undoneCaret: (paragraph: edit.paragraph, offset: edit.offset),
        also: bookmarks);
  }

  WoChange _updateToc(WoUpdateTableOfContents edit) {
    final WoTableOfContents table = edit.table;
    if (!table.options.isSupported) throw WoDocxException('not supported: ${table.instruction}');
    _editRoot = _root;
    final (List<XmlNode> entries, List<WoChange> bookmarks) = _tocContent(edit, table, edit.pageText, edit.emptyText);
    return _replaceToc(edit, table, entries, edit.caret, also: bookmarks);
  }

  WoChange _updateTocPageNumbers(WoUpdateTocPageNumbers edit) {
    final Map<String, WoTextPoint> targets = _bookmarkPlaces();
    final List<XmlNode> nodes = <XmlNode>[];
    for (final XmlNode node in edit.table._nodes) {
      final XmlNode copy = node.copy();
      nodes.add(copy);
      if (!_isW(copy, 'p')) continue;
      for (final _OpenField f in (_FieldReader().._read(copy as XmlElement)).all) {
        if (f.name != 'PAGEREF' || f.end == null) continue;
        final WoTextPoint? target = targets[_pageRefTarget(f.instruction.toString())];
        final String? text = target == null ? null : edit.pageText(target);
        if (text != null) _setFieldResult(f.runs(copy), text);
      }
    }
    return _replaceToc(edit, edit.table, nodes, edit.caret, keepPlace: true);
  }

  // Puts [nodes] in the place of the paragraphs of [table].
  WoChange _replaceToc(WoEdit edit, WoTableOfContents table, List<XmlNode> nodes, WoTextPoint? caret,
      {bool keepPlace = false, List<WoChange>? also}) {
    final XmlElement parent = table._first.parent! as XmlElement;
    final List<XmlNode> before = table._nodes;
    final int start = parent.children.indexOf(table._first);
    WoTextPoint after = (paragraph: WoParagraph._(this, nodes.whereType<XmlElement>().first), offset: 0);
    if (caret != null) {
      final int index = before.indexWhere((XmlNode n) => identical(n, caret.paragraph._element));
      if (index < 0) {
        after = caret;
      } else if (keepPlace) {
        final XmlElement now = nodes[index] as XmlElement;
        after = (paragraph: WoParagraph._(this, now), offset: min(caret.offset, _lengthOf(now)));
      }
    }
    parent.children.removeRange(start, start + before.length);
    parent.children.insertAll(start, nodes);
    _changed(parent);
    return WoChange._(this, edit, parent, start, before, nodes, (0, 0), (0, 0),
        fixedCaret: after,
        undoneCaret: caret ?? (paragraph: WoParagraph._(this, table._first), offset: 0),
        also: also);
  }

  WoChange _removeToc(WoRemoveTableOfContents edit) {
    final WoTableOfContents table = edit.table;
    final XmlElement? control = table._control;
    final XmlElement parent = (control ?? table._first).parent! as XmlElement;
    _editRoot = _root;
    final List<XmlNode> before = control == null ? table._nodes : <XmlNode>[control];
    final int start = parent.children.indexOf(before.first);
    final List<XmlNode> nodes = <XmlNode>[];
    if (control == null) {
      // what else is in the first and the last paragraph stays
      final List<XmlNode> rest = <XmlNode>[
        ..._aroundRun(table._first, table._begin, after: false),
        ..._aroundRun(table._last, table._end, after: true),
      ];
      final XmlElement? pPr = _childW(table._last, 'pPr');
      if (rest.any((XmlNode n) => _lengthOf(n) > 0) || (pPr != null && _childW(pPr, 'sectPr') != null)) {
        final XmlElement line = _newParagraph(parent);
        if (pPr != null) line.children.add(pPr.copy());
        line.children.addAll(rest);
        nodes.add(line);
      }
    }
    // the container needs a paragraph at its end
    final XmlNode? next = parent.children.skip(start + before.length).where((XmlNode n) => n is XmlElement && !_isW(n, 'sectPr')).firstOrNull;
    if (nodes.isEmpty && next == null) nodes.add(_newParagraph(parent));
    WoTextPoint? caret = edit.caret;
    if (caret == null || table.contains(caret.paragraph)) {
      final XmlElement at = (nodes.firstOrNull ?? next!) as XmlElement;
      final XmlElement p = _isW(at, 'p') ? at : at.descendantElements.firstWhere((XmlElement e) => _isW(e, 'p'), orElse: () => at);
      if (_isW(p, 'p')) {
        caret = (paragraph: WoParagraph._(this, p), offset: 0);
      } else {
        // only something unknown follows: a paragraph for the caret
        nodes.add(_newParagraph(parent));
        caret = (paragraph: WoParagraph._(this, nodes.single as XmlElement), offset: 0);
      }
    }
    final WoTextPoint undone = edit.caret ?? (paragraph: WoParagraph._(this, table._first), offset: 0);
    parent.children.removeRange(start, start + before.length);
    parent.children.insertAll(start, nodes);
    _changed(parent);
    return WoChange._(this, edit, parent, start, before, nodes, (0, 0), (0, 0), fixedCaret: caret, undoneCaret: undone);
  }

  // ---- the content of a table

  // Copies of the nodes of the paragraph [p] before (or [after]) its child
  // that holds [run].
  static List<XmlNode> _aroundRun(XmlElement p, XmlElement run, {required bool after}) {
    final int at = p.children.indexWhere((XmlNode n) =>
        identical(n, run) || (n is XmlElement && n.descendantElements.any((XmlElement e) => identical(e, run))));
    return <XmlNode>[
      for (final XmlNode n in after ? p.children.skip(at + 1) : p.children.take(at))
        if (!_isProperties(n)) n.copy(),
    ];
  }

  // The new paragraphs of [table], and the changes that gave the headings
  // their bookmarks (applied).
  (List<XmlNode>, List<WoChange>) _tocContent(
      WoEdit edit, WoTableOfContents table, WoPageTextOf? pageText, String emptyText) {
    final WoTocOptions options = table.options;
    final List<_TocHeading> headings = _tocHeadings(options);
    final XmlElement context = table._first;

    // the marks of the field; a run may hold more than one of them
    final List<XmlNode> opening = <XmlNode>[];
    int depth = 0;
    copying:
    for (final XmlElement run in table._codes) {
      final XmlElement copy = _shell(run);
      for (final XmlElement e in run.childElements) {
        if (_isProperties(e)) continue;
        final String? type = _isW(e, 'fldChar') ? _attrW(e, 'fldCharType') : null;
        if (opening.isEmpty && copy.childElements.every(_isProperties) && type != 'begin') continue;
        copy.children.add(e.copy());
        if (type == 'begin') depth++;
        if (type == 'end') depth--;
        if (type == 'separate' && depth == 1) {
          opening.add(copy);
          break copying;
        }
      }
      if (copy.childElements.any((XmlElement e) => !_isProperties(e))) opening.add(copy);
    }
    XmlElement run(XmlElement e, {XmlElement? properties}) => _newW(context, 'r')..children.addAll(<XmlNode>[?properties, e]);
    XmlElement mark(String type, {XmlElement? properties}) => run(
        _newW(context, 'fldChar')..attributes.add(_newAttrW(context, 'fldCharType', type)),
        properties: properties);
    if (!opening.any((XmlNode n) => n.descendantElements.any((XmlElement e) => _attrW(e, 'fldCharType') == 'separate'))) {
      opening.add(mark('separate'));
    }

    final List<XmlNode> result = <XmlNode>[];
    // text before the field stays in a paragraph of its own
    final List<XmlNode> prefix = _aroundRun(table._first, table._begin, after: false);
    if (prefix.any((XmlNode n) => _lengthOf(n) > 0)) {
      final XmlElement line = _newW(context, 'p')
        ..attributes.addAll(<XmlAttribute>[for (final XmlAttribute a in table._first.attributes) a.copy()]);
      final XmlElement? pPr = _childW(table._first, 'pPr')?.copy();
      if (pPr != null) {
        _removeChildrenW(pPr, 'sectPr');
        line.children.add(pPr);
      }
      line.children.addAll(<XmlNode>[...prefix, ...opening]);
      opening.clear();
      prefix.clear();
      result.add(line);
    }

    // the last paragraph
    final XmlElement last = _newParagraph(context);
    final XmlElement? lastProperties = _childW(table._last, 'pPr')?.copy();
    if (lastProperties != null) last.children.add(lastProperties);
    last.children.addAll(<XmlNode>[mark('end'), ..._aroundRun(table._last, table._end, after: true)]);

    if (headings.isEmpty) {
      final XmlElement line = _newParagraph(context)..children.addAll(<XmlNode>[...prefix, ...opening]);
      final XmlElement bold = _newW(context, 'rPr')
        ..children.addAll(<XmlNode>[_newW(context, 'b'), _newW(context, 'bCs'), _newW(context, 'noProof')]);
      line.children.add(run(_newW(context, 't')..innerText = emptyText, properties: bold));
      // (one paragraph, as in Word)
      line.children.addAll(<XmlNode>[
        for (final XmlNode n in last.children)
          if (!_isProperties(n)) n.copy(),
      ]);
      final XmlElement? pPr = _childW(last, 'pPr')?.copy();
      if (pPr != null) {
        if (_childValW(pPr, 'pStyle') != null && _isTocStyle(_childValW(pPr, 'pStyle')!)) _removeChildrenW(pPr, 'pStyle');
        _removeChildrenW(pPr, 'tabs');
        line.children.insert(0, pPr);
      }
      result.add(line);
      return (result, const <WoChange>[]);
    }

    final List<WoChange> bookmarks = _tocBookmarks(edit, headings);
    final int width = _widthFor(WoParagraph._(this, table._first));
    final String? linkStyle = options.links ? _tocStyle('Hyperlink', type: 'character') : null;
    for (final _TocHeading heading in headings) {
      final XmlElement line = _newParagraph(context);
      final String style = _tocStyle('TOC ${heading.level}');
      final XmlElement pPr = _newW(context, 'pPr')..children.add(_newW(context, 'pStyle', val: style));
      line.children.add(pPr);
      // Word sets a right tab stop where the style has none at all, and one
      // after a number where that of the style comes later
      final List<WoTabStop> stops = formats._tabs(formats._chain('paragraph', style, 'pPr'));
      final XmlElement tabs = _newW(context, 'tabs');
      XmlElement tab(String kind, int position, {String? leader}) => _newW(context, 'tab', val: kind)
        ..attributes.addAll(<XmlAttribute>[
          if (leader != null) _newAttrW(context, 'leader', leader),
          _newAttrW(context, 'pos', '$position'),
        ]);
      if (heading.beforeTab != null) {
        final int position = heading.tabStop;
        if (stops.isEmpty || position < stops.first.position) tabs.children.add(tab('left', position));
      }
      if (stops.isEmpty) tabs.children.add(tab('right', max(width - 10, 240), leader: 'dot'));
      if (tabs.children.isNotEmpty) pPr.children.add(tabs);
      pPr.children.add(_newW(context, 'rPr')..children.add(_newW(context, 'noProof')));

      line.children.addAll(<XmlNode>[...prefix, ...opening]);
      prefix.clear();
      opening.clear();

      final List<XmlNode> runs = _entryRuns(context, heading, linkStyle);
      if (options.hasPageNumber(heading.level)) {
        XmlElement plain() => _newW(context, 'rPr')
          ..children.addAll(<XmlNode>[_newW(context, 'noProof'), if (options.links) _newW(context, 'webHidden')]);
        final String? separator = options.separator;
        runs.add(run(separator == null ? _newW(context, 'tab') : _textW(context, separator), properties: plain()));
        runs.addAll(<XmlNode>[
          mark('begin', properties: plain()),
          run(_newW(context, 'instrText')
            ..setAttribute('xml:space', 'preserve')
            ..innerText = ' PAGEREF ${heading.bookmark} \\h ', properties: plain()),
          mark('separate', properties: plain()),
          run(_textW(context, pageText?.call((paragraph: heading.paragraph, offset: heading.start)) ?? '1'), properties: plain()),
          mark('end', properties: plain()),
        ]);
      }
      if (options.links) {
        line.children.add(_newW(context, 'hyperlink')
          ..attributes.addAll(<XmlAttribute>[_newAttrW(context, 'anchor', heading.bookmark), _newAttrW(context, 'history', '1')])
          ..children.addAll(runs));
      } else {
        line.children.addAll(runs);
      }
      result.add(line);
    }
    result.add(last);
    return (result, bookmarks);
  }

  // The runs with the number and the text of [heading].
  List<XmlNode> _entryRuns(XmlElement context, _TocHeading heading, String? linkStyle) {
    final List<XmlNode> result = <XmlNode>[];
    void add(String text, XmlElement? symbol, XmlElement rPr) {
      final XmlElement run = _newW(context, 'r')..children.add(rPr);
      if (symbol != null) run.children.add(symbol.copy());
      final StringBuffer pending = StringBuffer();
      void flush() {
        if (pending.isEmpty) return;
        run.children.add(_textW(context, pending.toString()));
        pending.clear();
      }

      for (final int c in text.codeUnits) {
        final String? element = switch (c) { 9 => 'tab', 10 => 'br', 0x2011 => 'noBreakHyphen', _ => null };
        if (element == null) {
          pending.writeCharCode(c);
        } else {
          flush();
          run.children.add(_newW(context, element));
        }
      }
      flush();
      result.add(run);
    }

    final XmlElement plain = _newW(context, 'rPr')
      ..children.addAll(<XmlNode>[if (linkStyle != null) _newW(context, 'rStyle', val: linkStyle), _newW(context, 'noProof')]);
    final WoListLabel? label = heading.label;
    if (label != null && label.text.isNotEmpty) {
      add('${label.text}${label.level.suffix == 'tab' ? '\t' : ' '}', null, plain.copy());
    }
    // neighbours with the same formatting become one run
    String text = '';
    XmlElement? properties;
    for (final _TocPiece piece in heading.pieces) {
      final XmlElement rPr = _entryFormat(context, plain, piece, heading.base, links: linkStyle != null);
      if (properties != null && (piece.symbol != null || rPr.toXmlString() != properties.toXmlString())) {
        add(text, null, properties);
        text = '';
        properties = null;
      }
      if (piece.symbol != null) {
        add('', piece.symbol, rPr);
      } else {
        text += piece.text;
        properties = rPr;
      }
    }
    if (properties != null) add(text, null, properties);
    return result;
  }

  // What of the formatting of [piece] an entry shows: what the heading does
  // not have from its style, without the size; in links also without
  // colour and underline.
  XmlElement _entryFormat(XmlElement context, XmlElement plain, _TocPiece piece, WoRunFormat base, {required bool links}) {
    final XmlElement rPr = plain.copy();
    final WoRunFormat f = piece.format;
    void set(bool wanted, String local, {String? val, XmlElement? from}) {
      if (!wanted) return;
      _insertOrdered(rPr, from?.copy() ?? _newW(context, local, val: val), local, _rPrOrder);
    }

    final XmlElement? direct = piece.direct;
    XmlElement? own(String local) => direct == null ? null : _childW(direct, local);
    if (f.font != base.font || f.fontOther != base.fontOther) {
      final XmlElement fonts = own('rFonts')?.copy() ?? _newW(context, 'rFonts');
      if (own('rFonts') == null) {
        _setAttrW(fonts, 'ascii', f.font);
        _setAttrW(fonts, 'hAnsi', f.fontOther);
      }
      _insertOrdered(rPr, fonts, 'rFonts', _rPrOrder);
    }
    set(f.bold && !base.bold, 'b');
    set(f.italic && !base.italic, 'i');
    set(f.caps && !base.caps, 'caps');
    set(f.smallCaps && !base.smallCaps, 'smallCaps');
    set(f.strike && !base.strike, 'strike');
    set(f.doubleStrike && !base.doubleStrike, 'dstrike');
    set(f.characterSpacing != base.characterSpacing, 'spacing', val: '${f.characterSpacing}');
    set(f.position != base.position, 'position', val: '${f.position}');
    set(f.highlight != null && f.highlight != base.highlight, 'highlight', val: f.highlight);
    set(f.verticalAlign != null && f.verticalAlign != base.verticalAlign, 'vertAlign', val: f.verticalAlign);
    set(own('shd') != null, 'shd', from: own('shd'));
    set(own('lang') != null, 'lang', from: own('lang'));
    if (!links) {
      set(f.color != null && f.color != base.color, 'color', val: f.color);
      set(f.underline != null && f.underline != base.underline, 'u', val: f.underline);
    }
    return rPr;
  }

  // Shows [text] as the result of the field with the runs [runs].
  static void _setFieldResult(List<XmlElement> runs, String text) {
    int depth = 0;
    bool inResult = false;
    XmlElement? target;
    int at = 0;
    for (final XmlElement run in runs) {
      for (final XmlElement e in run.childElements.toList()) {
        if (_isW(e, 'fldChar')) {
          switch (_attrW(e, 'fldCharType')) {
            case 'begin':
              depth++;
            case 'end':
              depth--;
            case 'separate':
              if (depth == 1) {
                inResult = true;
                if (target == null) {
                  target = run;
                  at = run.children.indexOf(e) + 1;
                }
              }
          }
        } else if (inResult && _lengthOf(e) > 0) {
          // the first text gives the new one its formatting
          if (target == null || !identical(target, run) && _childW(target, 't') == null) {
            target = run;
            at = run.children.indexOf(e);
          }
          e.remove();
          if (_childW(target, 't') == null) target.children.insert(at, _textW(run, text));
        }
      }
    }
    if (target != null && _childW(target, 't') == null) target.children.insert(at, _textW(target, text));
  }

  // ---- bookmarks and styles

  // Gives each of [headings] a bookmark, if it has none for tables of
  // contents. The paragraphs stay the same elements: a bookmark changes
  // neither text nor layout.
  List<WoChange> _tocBookmarks(WoEdit edit, List<_TocHeading> headings) {
    final ({Set<String> names, int id}) used = _bookmarksInUse();
    final Set<String> names = used.names;
    int id = used.id;
    final Map<String, WoTextPoint> places = _bookmarkPlaces();
    final Map<XmlElement, String> existing = Map<XmlElement, String>.identity();
    for (final MapEntry<String, WoTextPoint> e in places.entries) {
      if (e.key.startsWith('_Toc')) existing.putIfAbsent(e.value.paragraph._element, () => e.key);
    }
    final List<WoChange> changes = <WoChange>[];
    int number = 100000000 + _random.nextInt(800000000);
    for (final _TocHeading heading in headings) {
      final XmlElement p = heading.paragraph._element;
      final String? there = existing[p];
      // (one before a page break would give the page before)
      if (there != null && places[there]!.offset >= heading.start) {
        heading.bookmark = there;
        continue;
      }
      while (names.contains('_Toc$number')) {
        number++;
      }
      heading.bookmark = '_Toc$number';
      names.add(heading.bookmark);

      // the children of the paragraph that hold the text listed
      int first = -1;
      int last = -1;
      int firstAt = 0;
      int position = 0;
      for (int i = 0; i < p.children.length; i++) {
        final int length = _isProperties(p.children[i]) ? 0 : _lengthOf(p.children[i]);
        if (length > 0 && first < 0 && heading.start < position + length) {
          first = i;
          firstAt = position;
        }
        if (length > 0 && position < heading.end) last = i;
        position += length;
      }
      final List<XmlNode> before = p.children.sublist(first, last + 1);
      final List<XmlNode> after = before.toList();
      int lead = 0;
      if (heading.start > firstAt && _isW(before.first, 'r')) {
        // text and a page break before it in one run
        final XmlElement run = before.first.copy() as XmlElement;
        final XmlElement? rest = _splitElement(run, heading.start - firstAt);
        if (rest != null) {
          after.replaceRange(0, 1, <XmlNode>[run, rest]);
          lead = 1;
        }
      }
      after.insert(
          lead,
          _newW(p, 'bookmarkStart')
            ..attributes.addAll(<XmlAttribute>[_newAttrW(p, 'id', '$id'), _newAttrW(p, 'name', heading.bookmark)]));
      after.add(_newW(p, 'bookmarkEnd')..attributes.add(_newAttrW(p, 'id', '$id')));
      id++;
      p.children.removeRange(first, last + 1);
      p.children.insertAll(first, after);
      _changed(p);
      changes.add(WoChange._(this, edit, p, first, before, after, (0, 0), (0, 0)));
    }
    return changes;
  }

  bool _isTocStyle(String id) =>
      (_childValW(formats._styles['paragraph:$id'], 'name') ?? '').toLowerCase().startsWith('toc ');

  // The id of the style [name], added with Word's definition if missing.
  String _tocStyle(String name, {String type = 'paragraph'}) {
    final String? found = formats._styleIdByName(type, name);
    if (found != null) return found;
    if (type == 'paragraph') {
      if (name == 'TOC Heading' && formats.paragraphStyleId('Heading 1') == null) _addBuiltInStyle('Heading 1');
      return _addBuiltInStyle(name);
    }
    return _characterStyle(name,
        id: name, rPr: '<w:color w:val="0563C1" w:themeColor="hyperlink"/><w:u w:val="single"/>');
  }

  // The id of the character style [name], added with the formatting [rPr] and
  // the [id] (or a similar one) if missing.
  String _characterStyle(String name, {required String id, required String rPr}) {
    final String? found = formats._styleIdByName('character', name);
    if (found != null) return found;
    final (String part, XmlElement root) = _stylesRoot();
    final Set<String> ids = <String>{for (final XmlElement s in _childrenW(root, 'style')) ?_attrW(s, 'styleId')};
    String free = id;
    for (int n = 1; ids.contains(free); n++) {
      free = '$id$n';
    }
    final String? base = formats._defaultStyles['character'];
    _addStyles(
        root,
        '<w:style w:type="character" w:styleId="$free"><w:name w:val="$name"/>'
        '${base == null ? '' : '<w:basedOn w:val="$base"/>'}<w:uiPriority w:val="99"/><w:unhideWhenUsed/>'
        '<w:rPr>$rPr</w:rPr></w:style>');
    package.markXmlChanged(part);
    _formats = null;
    return free;
  }
}

// A `w:t` with [text].
XmlElement _textW(XmlElement context, String text) {
  final XmlElement t = _newW(context, 't')..innerText = text;
  if (text.trim() != text || text.contains('  ')) t.setAttribute('xml:space', 'preserve');
  return t;
}
