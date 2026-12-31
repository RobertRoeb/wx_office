// Lists on and off: bullets and numbering for a range of paragraphs.

part of '../../wo_docx.dart';

/// The kind of a list made with [WoSetList].
enum WoListKind {
  /// Bullets: •, o, ▪ by level (as Word: Symbol, Courier New, Wingdings).
  bullet,

  /// Numbers: 1., 1a., i. by level (below 3. come 3a., 3b., then 4.).
  number,
}

/// Puts the paragraphs from [start] to [end] into a list of [kind], or
/// takes them out of their lists ([kind] null), as Word's Bullets and
/// Numbering buttons do.
///
/// On: the paragraphs continue the list of the paragraph before them if it
/// is a list of the same kind, else a new list is defined in the numbering
/// part (made if there is none). A paragraph keeps its level if it was in a
/// list already, else it gets level 0. Direct left and first line indents
/// are removed, so that the indents of the level apply.
///
/// Off: the numbering is removed (`w:numId` 0 where the paragraph style
/// gives a list).
///
/// As [WoFormatParagraphs], the last paragraph is left out when [end] is
/// at its start. Undo restores the paragraphs; a list defined in the
/// numbering part stays there, unused (harmless; Word removes such
/// definitions when it saves).
///
/// ```dart
/// document.apply(WoSetList((paragraph: first, offset: 0), (paragraph: last, offset: 3), WoListKind.number));
/// ```
final class WoSetList extends WoEdit {
  /// Creates the edit.
  const WoSetList(this.start, this.end, this.kind, {this.continued});

  /// One end of the range.
  final WoTextPoint start;

  /// The other end.
  final WoTextPoint end;

  /// The kind of list, null to take the paragraphs out of their lists.
  final WoListKind? kind;

  /// A paragraph whose list is continued if it is one of [kind] (for table
  /// cells one after the other).
  final WoParagraph? continued;
}

/// The kind of list [paragraph] is in, null for none (see
/// [WoFormats.listOf]): bullets if its level shows a bullet, else numbers.
WoListKind? woListKindOf(WoDocument document, WoParagraph paragraph) {
  final WoListItem? item = document.formats.listOf(paragraph);
  if (item == null) return null;
  final WoListLevel? level = document._numbering.level(item.numId, item.level);
  if (level == null) return null;
  return level.isBullet ? WoListKind.bullet : WoListKind.number;
}

// Removes the direct left and first line indents, so that those of the list
// level apply.
void _removeListIndents(XmlElement pPr) {
  final XmlElement? ind = _childW(pPr, 'ind');
  if (ind == null) return;
  for (final String attribute in <String>[
    'left', 'start', 'leftChars', 'startChars', //
    'firstLine', 'hanging', 'firstLineChars', 'hangingChars',
  ]) {
    _setAttrW(ind, attribute, null);
  }
  if (ind.attributes.isEmpty && ind.children.isEmpty) ind.remove();
}

extension on WoDocument {
  WoChange _setList(WoSetList edit) {
    final (WoTextPoint a, WoTextPoint b) = _orderedEnds(edit.start, edit.end);
    final bool skipLast =
        b.offset == 0 && !identical(a.paragraph._element, b.paragraph._element) && _lengthOf(b.paragraph._element) > 0;
    final WoListKind? kind = edit.kind;
    // the list to use: that of the paragraph before, of the first
    // paragraph, or a new one (defined before the paragraphs are recorded)
    int? numId;
    if (kind != null) {
      for (final XmlElement? p in <XmlElement?>[
        edit.continued?._element,
        _previousParagraph(a.paragraph._element),
        a.paragraph._element,
      ]) {
        if (p == null) continue;
        final WoParagraph paragraph = WoParagraph._(this, p);
        if (woListKindOf(this, paragraph) == kind) {
          numId = formats.listOf(paragraph)!.numId;
          break;
        }
      }
      numId ??= _defineList(kind);
    }
    return _record(edit, a.paragraph._element, b.paragraph._element, (List<XmlElement> working) {
      final List<XmlElement> paragraphs = _paragraphsFromTo(working.first, working.last);
      if (skipLast) paragraphs.removeLast();
      _formatRecorded(paragraphs, () {
        for (final XmlElement p in paragraphs) {
          final WoParagraph paragraph = WoParagraph._(this, p);
          final WoListItem? before = formats.listOf(paragraph);
          XmlElement? pPr = _childW(p, 'pPr');
          if (pPr == null) {
            pPr = _newW(p, 'pPr');
            p.children.insert(0, pPr);
          }
          _removeChildrenW(pPr, 'numPr');
          if (numId != null) {
            final XmlElement numPr = _ensureChildW(pPr, 'numPr', _pPrOrder);
            numPr.children.add(_newW(numPr, 'ilvl', val: '${before?.level ?? 0}'));
            numPr.children.add(_newW(numPr, 'numId', val: '$numId'));
            _removeListIndents(pPr);
          } else if (formats.listOf(paragraph) != null) {
            // the paragraph style gives a list: switch it off
            final XmlElement numPr = _ensureChildW(pPr, 'numPr', _pPrOrder);
            numPr.children.add(_newW(numPr, 'numId', val: '0'));
          }
          if (pPr.children.isEmpty && pPr.attributes.isEmpty) pPr.remove();
        }
      });
      return (working, (0, a.offset), (working.length - 1, b.offset));
    });
  }

  // The paragraph before [p] in its container, null if there is none
  // (something else, such as a table, is before it).
  XmlElement? _previousParagraph(XmlElement p) {
    XmlNode? node = p.previousSibling;
    while (node != null && node is! XmlElement) {
      node = node.previousSibling;
    }
    return node is XmlElement && _isW(node, 'p') ? node : null;
  }

  // Defines a new list of [kind] in the numbering part (an abstract
  // numbering with nine levels and a list using it) and returns its id.
  int _defineList(WoListKind kind) {
    String? part = package.numberingPart;
    if (part == null) {
      part = 'word/numbering.xml';
      int n = 1;
      while (package.hasPart(part!)) {
        part = 'word/numbering${n++}.xml';
      }
      package.addPart(part, utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n<w:numbering xmlns:w="$woNsW"/>'),
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml');
      package.addRelationship(mainPart, woRelNumbering, part);
    }
    final XmlElement root = package.xmlOf(part).rootElement;
    int abstractId = 0;
    int numId = 1;
    XmlElement? lastAbstract;
    for (final XmlElement element in root.childElements) {
      if (_isW(element, 'abstractNum')) {
        lastAbstract = element;
        final int? id = _int(_attrW(element, 'abstractNumId'));
        if (id != null && id >= abstractId) abstractId = id + 1;
      } else if (_isW(element, 'num')) {
        final int? id = _int(_attrW(element, 'numId'));
        if (id != null && id >= numId) numId = id + 1;
      }
    }
    final XmlElement abstract = _newW(root, 'abstractNum');
    _setAttrW(abstract, 'abstractNumId', '$abstractId');
    abstract.children.add(_newW(root, 'multiLevelType', val: 'hybridMultilevel'));
    for (int level = 0; level < 9; level++) {
      abstract.children.add(_listLevel(root, kind, level));
    }
    // all abstract numberings come before the lists (schema order)
    if (lastAbstract != null) {
      root.children.insert(root.children.indexOf(lastAbstract) + 1, abstract);
    } else {
      root.children.insert(0, abstract);
    }
    final XmlElement num = _newW(root, 'num');
    _setAttrW(num, 'numId', '$numId');
    num.children.add(_newW(root, 'abstractNumId', val: '$abstractId'));
    final XmlElement? lastNum = root.childElements.where((XmlElement e) => _isW(e, 'num')).lastOrNull;
    root.children.insert(lastNum != null ? root.children.indexOf(lastNum) + 1 : root.children.indexOf(abstract) + 1, num);
    package.markXmlChanged(part);
    _numberingDefinitions = null;
    _labels = null;
    return numId;
  }

  // Level [level] of a new list, as Word makes them, but the letters with the
  // number they belong to: 3a. instead of a.
  XmlElement _listLevel(XmlElement context, WoListKind kind, int level) {
    final XmlElement lvl = _newW(context, 'lvl');
    _setAttrW(lvl, 'ilvl', '$level');
    lvl.children.add(_newW(context, 'start', val: '1'));
    final (String format, String text, String? font) = switch (kind) {
      WoListKind.bullet => switch (level % 3) {
          0 => ('bullet', '\uF0B7', 'Symbol'),
          1 => ('bullet', 'o', 'Courier New'),
          _ => ('bullet', '\uF0A7', 'Wingdings'),
        },
      WoListKind.number => (
          const <String>['decimal', 'lowerLetter', 'lowerRoman'][level % 3],
          level % 3 == 1 ? '%$level%${level + 1}.' : '%${level + 1}.',
          null,
        ),
    };
    lvl.children.add(_newW(context, 'numFmt', val: format));
    lvl.children.add(_newW(context, 'lvlText', val: text));
    lvl.children.add(_newW(context, 'lvlJc', val: 'left'));
    final XmlElement pPr = _newW(context, 'pPr');
    final XmlElement ind = _newW(context, 'ind');
    _setAttrW(ind, 'left', '${720 * (level + 1)}');
    // (more room for a label such as 12a.)
    _setAttrW(ind, 'hanging', kind == WoListKind.number && level % 3 == 1 ? '540' : '360');
    pPr.children.add(ind);
    lvl.children.add(pPr);
    if (font != null) {
      final XmlElement rPr = _newW(context, 'rPr');
      final XmlElement fonts = _newW(context, 'rFonts');
      _setAttrW(fonts, 'ascii', font);
      _setAttrW(fonts, 'hAnsi', font);
      _setAttrW(fonts, 'hint', 'default');
      rPr.children.add(fonts);
      lvl.children.add(rPr);
    }
    return lvl;
  }
}
