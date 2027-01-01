// Captions of pictures and tables: "Figure 1: …", numbered with the field SEQ.

part of '../../wo_docx.dart';

/// A number that counts captions (the field `SEQ`), as [WoCaptions.captions]
/// gives them.
final class WoCaption {
  WoCaption._(this.paragraph, this.field, this._index, this.number);

  /// The paragraph with the caption.
  final WoParagraph paragraph;

  /// The field with the number.
  final WoField field;

  // which field of the paragraph it is
  final int _index;

  /// The number that it should show; null where that is not known (`\s` with
  /// something else than a level).
  final String? number;

  /// What is counted: `Figure`, `Table`. Every name has numbers of its own.
  String get sequence => _sequenceOf(field);

  /// The text before the number: `Figure`, `Table`.
  String get label => paragraph.text.substring(0, field.begin).trim();

  /// The number shown.
  String get shown => paragraph.text.substring(field.start, field.end);

  static String _sequenceOf(WoField field) =>
      RegExp(r'^\S+\s+"?([^\s"\\]+)').firstMatch(field.instruction)?.group(1) ?? '';
}

/// The captions of a document.
extension WoCaptions on WoDocument {
  /// The numbers of captions in the body and its text boxes, in the order in
  /// which they are counted: those in a text box directly after the paragraph that
  /// it is attached to.
  List<WoCaption> get captions {
    final List<WoCaption> result = <WoCaption>[];
    final Map<String, int> last = <String, int>{};
    // the heading of every level since which a sequence counts
    Map<WoParagraph, int>? levels;
    final Map<int, int> seen = <int, int>{};
    final Map<String, int> countedIn = <String, int>{};
    final List<WoParagraph> all = withTextBoxes(paragraphs).toList();
    final bool restarts = all.any((WoParagraph p) => p.fields.any((WoField f) => f.name == 'SEQ' && f.instruction.contains(r'\s')));
    for (final WoParagraph p in all) {
      if (restarts) {
        levels ??= <WoParagraph, int>{for (final ({WoParagraph paragraph, int level}) h in headings) h.paragraph: h.level};
        final int? level = levels[p];
        if (level != null) {
          for (int l = level; l <= 9; l++) {
            seen[l] = (seen[l] ?? 0) + 1;
          }
        }
      }
      final List<WoField> fields = p.fields;
      for (int i = 0; i < fields.length; i++) {
        final WoField f = fields[i];
        if (f.name != 'SEQ') continue;
        final String key = WoCaption._sequenceOf(f).toLowerCase();
        String? option(String letter) =>
            RegExp('\\\\$letter(?:\\s+"?([^\\s"\\\\]+))?', caseSensitive: false).firstMatch(f.instruction)?.group(1) ??
            (RegExp('\\\\$letter(?:\\s|\$)', caseSensitive: false).hasMatch(f.instruction) ? '' : null);
        bool isKnown = key.isNotEmpty;
        final String? restart = option('s');
        if (restart != null) {
          final int? level = int.tryParse(restart);
          if (level == null || level < 1 || level > 9) isKnown = false;
          final int now = seen[level] ?? 0;
          if (countedIn['$key $level'] != now) last[key] = 0;
          countedIn['$key $level'] = now;
        }
        int value = last[key] ?? 0;
        final String? reset = option('r');
        if (reset != null) {
          value = int.tryParse(reset) ?? value;
          if (int.tryParse(reset) == null) isKnown = false;
        } else if (option('c') == null) {
          value++;
        }
        last[key] = value;
        // (\h hides the number, unless a format is given)
        if (option('h') != null && f._formats.isEmpty) isKnown = false;
        result.add(WoCaption._(p, f, i, isKnown ? f._shown(value, 'decimal') : null));
      }
    }
    return result;
  }

  /// Whether a caption can be given to the object at [at], the table around it
  /// or its paragraph: only in the body and its text boxes, and not for a
  /// floating object in a text box.
  bool canInsertCaption(WoTextPoint at) =>
      _partOf(at.paragraph._element) == mainPart &&
      (textBoxOf(at.paragraph) == null || objectAt(at.paragraph, at.offset)?.floating == null);

  // The name that the numbers of [label] are counted with.
  static String _sequence(String label) => label.trim().replaceAll(RegExp(r'[\s"\\]+'), '_');

  // A paragraph of the style Caption for the object at the place of the edit.
  WoChange _addCaption(WoAddCaption edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    final WoTextPoint at = (paragraph: edit.paragraph, offset: edit.offset);
    if (!canInsertCaption(at)) throw const WoDocxException('a caption is only possible in the body text');
    final WoObject? object = objectAt(edit.paragraph, edit.offset);
    final String style = formats.paragraphStyleId('Caption') ?? _addBuiltInStyle('Caption');
    if (object?.floating != null) return _addCaptionBox(edit, object!, style);

    XmlElement? table;
    if (object == null) {
      for (XmlNode? n = p.parent; n is XmlElement && !_isW(n, 'txbxContent'); n = n.parent) {
        if (_isW(n, 'tbl')) {
          table = n;
          break;
        }
      }
    }
    final XmlElement beside = table ?? p;
    final XmlElement parent = beside.parent! as XmlElement;
    final XmlElement caption = _captionParagraph(parent, style, keepNext: edit.above);
    final XmlElement pPr = _childW(caption, 'pPr')!;
    final XmlElement? own = table == null ? _childW(p, 'pPr') : null;
    final XmlElement? alignment = own == null ? null : _childW(own, 'jc');
    if (alignment != null) pPr.children.add(alignment.copy());
    final int index = parent.children.indexOf(beside);
    if (edit.above) return _replaceNodes(edit, parent, index, <XmlNode>[], <XmlNode>[caption], _startOf(caption), undone: at);
    final XmlElement? section = own == null ? null : _childW(own, 'sectPr');
    if (section == null) {
      return _replaceNodes(edit, parent, index + 1, <XmlNode>[], <XmlNode>[caption], _startOf(caption), undone: at);
    }
    // the caption ends the section now
    final XmlElement first = p.copy();
    _removeChildrenW(_childW(first, 'pPr')!, 'sectPr');
    pPr.children.add(section.copy());
    return _replaceNodes(edit, parent, index, <XmlNode>[p], <XmlNode>[first, caption], _startOf(caption), undone: at);
  }

  WoTextPoint _startOf(XmlElement p) => (paragraph: WoParagraph._(this, p), offset: 0);

  XmlElement _captionParagraph(XmlElement context, String style, {bool keepNext = false}) {
    final XmlElement caption = _newParagraph(context);
    caption.children.add(_newW(caption, 'pPr')
      ..children.addAll(<XmlNode>[_newW(caption, 'pStyle', val: style), if (keepNext) _newW(caption, 'keepNext')]));
    _recorder?.insertMark(caption);
    return caption;
  }

  // The space between a floating picture and its caption.
  static const int _captionGap = 90;

  // A text box as wide as the floating [object] below it, attached to the same
  // paragraph, as Word makes it.
  WoChange _addCaptionBox(WoAddCaption edit, WoObject object, String style) {
    final XmlElement p = edit.paragraph._element;
    final int? width = object.width, height = object.height;
    if (width == null || height == null || width < 1 || height < 1) throw const WoDocxException('the object has no size');
    if (edit.above) throw const WoDocxException('the caption of a floating object goes below it');
    final WoFloating place = object.floating!;
    const int boxHeight = 400; // (until it is fitted to the text)
    int order = 1;
    for (final XmlElement e in _rootOf(p)!.descendantElements) {
      if (e.name.local != 'anchor' || e.name.namespaceUri != WoRun._nsWp) continue;
      order = max(order, (_int(e.getAttribute('relativeHeight')) ?? 0) + 1);
    }
    final WoFloating below = place.copyWith(
        verticalFrom: place.verticalFrom,
        y: _topOf(edit.paragraph, place, height) + height + _captionGap,
        wrap: place.wrap == WoWrap.tight || place.wrap == WoWrap.through ? WoWrap.square : null,
        zOrder: order);
    final int id = _random.nextInt(0x7FFFFFFE) + 1;
    final int w = width * _emuPerTwip;
    const int h = boxHeight * _emuPerTwip;
    final XmlElement anchor = below._toAnchor(order);
    final int wrapping = anchor.children.indexWhere((XmlNode n) => n is XmlElement && n.name.local.startsWith('wrap'));
    final String content = (_newW(p, 'x')..children.add(_captionParagraph(p, style))).innerXml;
    // (the prefix of the document for `w`, wherever it is declared)
    final String w0 = _qualifiedW(p, 'x').split(':').reversed.skip(1).firstOrNull ?? '';
    String tag(String local) => w0.isEmpty ? local : '$w0:$local';
    final String declared = '${w0.isEmpty ? 'xmlns' : 'xmlns:$w0'}="$woNsW" xmlns:w14="$woNsW14"';
    final String text = '<${tag('txbxContent')}>$content</${tag('txbxContent')}>';
    final XmlElement parsed = XmlDocument.parse('<x $declared xmlns:wp="${WoRun._nsWp}">'
            '<wp:extent cx="$w" cy="$h"/><wp:effectExtent l="0" t="0" r="0" b="0"/>'
            '<wp:docPr id="$id" name="Text Box $id"/><wp:cNvGraphicFramePr/>'
            '<a:graphic xmlns:a="$_woNsA"><a:graphicData uri="$_nsShape"><wps:wsp xmlns:wps="$_nsShape"><wps:cNvSpPr txBox="1"/>'
            '<wps:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
            '<a:solidFill><a:prstClr val="white"/></a:solidFill><a:ln><a:noFill/></a:ln></wps:spPr>'
            '<wps:txbx>$text</wps:txbx><wps:bodyPr rot="0" vert="horz" wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" '
            'anchor="t" anchorCtr="0"><a:spAutoFit/></wps:bodyPr></wps:wsp></a:graphicData></a:graphic></x>')
        .rootElement;
    final List<XmlElement> parts = <XmlElement>[for (final XmlElement e in parsed.childElements) e.copy()];
    anchor.children
      ..insertAll(wrapping + 1, parts.skip(2))
      ..insertAll(wrapping, parts.take(2));
    String points(int twips) => '${twips / 20}pt';
    final String box = '<${tag('r')} $declared><mc:AlternateContent xmlns:mc="$woNsMc"><mc:Choice xmlns:wps="$_nsShape" Requires="wps">'
        '<${tag('drawing')}>${anchor.toXmlString()}</${tag('drawing')}></mc:Choice>'
        '<mc:Fallback><${tag('pict')}><v:rect xmlns:v="$_nsVml" id="Text Box $id" style="position:absolute;margin-left:${points(below.x)};'
        'margin-top:${points(below.y)};width:${points(width)};height:${points(boxHeight)};z-index:$order" stroked="f">'
        '<v:textbox inset="0,0,0,0">$text</v:textbox></v:rect></${tag('pict')}></mc:Fallback></mc:AlternateContent></${tag('r')}>';
    final XmlElement run = XmlDocument.parse(box).rootElement;
    final WoChange change = _record(edit, p, p, (List<XmlElement> working) {
      final XmlElement placed = run.copy();
      WoPicturePlaces._insertRun(working.first, edit.offset + 1, placed);
      _recorder?.insertRuns(<XmlElement>[placed]);
      return (working, (0, edit.offset), (0, edit.offset + 2));
    });
    final WoParagraph host = change.caret.paragraph;
    final XmlElement content0 = _textBoxesIn(_objectAt(host._element, edit.offset + 1)!).first;
    return WoChange._(this, edit, change._parent, change._start, change._before, change._after, (0, 0), (0, 0),
        fixedCaret: _startOf(_childW(content0, 'p')!), undoneCaret: (paragraph: edit.paragraph, offset: edit.offset));
  }

  // The top edge of an object [height] high at [place], from that of the area
  // its place counts from.
  int _topOf(WoParagraph paragraph, WoFloating place, int height) {
    if (place.verticalAlign == null) return place.y;
    final List<WoSection> all = sections;
    final WoSectionProperties page = all[sectionIndexOf(paragraph).clamp(0, all.length - 1)].properties;
    final int pageHeight = page.pageHeight ?? 15840;
    final int area = switch (place.verticalFrom) {
      'page' => pageHeight,
      'margin' => pageHeight - (page.marginTop ?? 1440).abs() - (page.marginBottom ?? 1440).abs(),
      'topMargin' => (page.marginTop ?? 1440).abs(),
      'bottomMargin' => (page.marginBottom ?? 1440).abs(),
      _ => height,
    };
    return switch (place.verticalAlign) {
      'center' => (area - height) ~/ 2,
      'bottom' || 'outside' => area - height,
      _ => 0,
    };
  }

  // Shows the right numbers in the captions. The paragraphs stay the same.
  WoChange _updateCaptions(WoUpdateCaptions edit) {
    final List<WoChange> done = <WoChange>[];
    WoTextPoint caret = edit.caret;
    for (final WoCaption c in captions) {
      final String? number = c.number;
      if (number == null || number == c.shown) continue;
      final XmlElement p = c.paragraph._element;
      _OpenField field() => (_FieldReader().._read(p)).all.where((_OpenField f) => f.end != null).elementAt(c._index);
      int indexIn(XmlElement run) => p.children.indexWhere((XmlNode n) => identical(n, run) || run.ancestors.any((XmlNode a) => identical(a, n)));
      final _OpenField now = field();
      final int start = indexIn(now.beginElement!), end = indexIn(now.endElement!) + 1;
      final int before = _lengthOf(p);
      final List<XmlNode> old = p.children.sublist(start, end);
      final WoChange change = _replaceNodes(edit, p, start, old, <XmlNode>[for (final XmlNode n in old) n.copy()], caret);
      final _OpenField f = field();
      _setFieldResult(f.runs(p), number, simple: _isW(f.beginElement!, 'fldSimple'));
      done.add(change);
      if (identical(caret.paragraph._element, p) && caret.offset > c.field.begin) {
        final int by = _lengthOf(p) - before;
        caret = (paragraph: caret.paragraph, offset: max(caret.offset + (caret.offset >= c.field.end ? by : 0), 0).clamp(0, _lengthOf(p)));
      }
      final WoChange? copy = _fallbackOf(change);
      // (before it: [apply] copies the last one again)
      if (copy != null) done.insert(done.length - 1, copy);
    }
    if (done.isEmpty) throw const WoDocxException('the numbers of the captions are right');
    final WoChange main = done.removeLast();
    return WoChange._(this, edit, main._parent, main._start, main._before, main._after, (0, 0), (0, 0),
        also: done, fixedCaret: caret, undoneCaret: edit.caret);
  }
}

/// Captions in transactions of a history.
///
/// ```dart
/// history.transact('Caption', () => history.insertCaption(
///     (paragraph: paragraph, offset: 0), label: 'Figure', text: 'The lake'));   // "Figure 1: The lake"
/// ```
extension WoCaptionEdits on WoHistory {
  /// Gives the object at [at] a caption in the open transaction (see
  /// [transact]): [label], the number, and [text], with a colon between them if it
  /// begins with a letter or digit. Without an object there the table around the
  /// place gets one, or else the paragraph. The numbers of the other captions are
  /// put right.
  ///
  /// It is a paragraph of the style Caption [above] the paragraph or table or below
  /// it (if not given: above a table, below everything else), and stays on the same page. The caption of a floating object is in
  /// a text box below it, which does not move with it. Returns the end of the
  /// caption.
  WoTextPoint insertCaption(WoTextPoint at, {required String label, String text = '', bool? above}) {
    final String name = label.trim();
    final String sequence = WoCaptions._sequence(name);
    if (sequence.isEmpty || name.contains('\n')) throw const WoDocxException('a caption needs a label');
    final WoObject? object = document.objectAt(at.paragraph, at.offset);
    final bool inTable = object == null && document.cellOf(at.paragraph) != null;
    final bool isAbove = above ?? inTable;
    WoTextPoint place = at;
    if (!isAbove && !inTable && object?.floating == null && document.canInsertCaption(at)) {
      final WoParagraph kept =
          apply(WoFormatParagraphs(at, at, const WoParagraphSettings(keepWithNext: true))).paragraphs.first;
      place = (paragraph: kept, offset: at.offset);
    }
    WoTextPoint end = apply(WoAddCaption(place.paragraph, place.offset, above: isAbove)).caret;
    end = apply(WoInsertText(end.paragraph, 0, '$name ')).caret;
    end = apply(WoInsertField(end.paragraph, end.offset, 'SEQ $sequence \\* ARABIC')).caret;
    final String rest = text.trim();
    if (rest.isNotEmpty) {
      final String between = RegExp(r'^[\p{L}\p{N}]', unicode: true).hasMatch(rest) ? ': ' : rest.startsWith(RegExp('[:.,;)]')) ? '' : ' ';
      end = apply(WoInsertText(end.paragraph, end.offset, '$between$rest')).caret;
    }
    return updateCaptions(end);
  }

  /// Shows the right numbers in all captions, in the open transaction. Returns
  /// where [caret] is then.
  WoTextPoint updateCaptions(WoTextPoint caret) =>
      document.captions.any((WoCaption c) => c.number != null && c.number != c.shown)
          ? apply(WoUpdateCaptions(caret)).caret
          : caret;
}

/// Adds an empty paragraph of the style Caption for the object at [offset] of
/// [paragraph], or the table or paragraph there; see
/// [WoCaptionEdits.insertCaption], which also fills it. The caret goes into it.
final class WoAddCaption extends WoEdit {
  /// Creates the edit.
  const WoAddCaption(this.paragraph, this.offset, {this.above = false});

  /// The paragraph.
  final WoParagraph paragraph;

  /// The place in it.
  final int offset;

  /// Whether the caption goes above; not for floating objects.
  final bool above;
}

/// Shows the right numbers in all captions ([WoCaption.number]). Refused if they
/// are right. This is not recorded as a tracked change.
final class WoUpdateCaptions extends WoEdit {
  /// Creates the edit.
  const WoUpdateCaptions(this.caret);

  /// Where the caret is; it stays there.
  final WoTextPoint caret;
}
