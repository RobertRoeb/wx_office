// Paragraphs, the inline content of a paragraph and runs.

part of '../../wo_docx.dart';

/// Character for content of a run that is not text (a drawing, a footnote
/// reference, an embedded object) in [WoRun.text]: U+FFFC OBJECT
/// REPLACEMENT CHARACTER.
const String woObjectCharacter = '\uFFFC';

/// A paragraph (`w:p`).
final class WoParagraph extends WoBlock {
  WoParagraph._(super.document, super.element) : super._();

  /// The paragraph id (`w14:paraId`, eight hex digits), or null if the file
  /// has none.
  String? get paraId => _attribute(_element, 'paraId', woNsW14)?.value;

  /// A number that changes when something in the paragraph is changed while it
  /// stays the same paragraph: the text in its shapes, or their size.
  int get contentVersion => document._contentVersions[_element] ?? 0;

  /// The paragraph directly before it in the same container (the body, a table
  /// cell), null if there is a table or nothing.
  WoParagraph? get previous {
    final List<XmlNode> siblings = _element.parent?.children ?? const <XmlNode>[];
    for (int i = siblings.indexOf(_element) - 1; i >= 0; i--) {
      final XmlNode node = siblings[i];
      if (node is XmlElement) return _isW(node, 'p') ? WoParagraph._(document, node) : null;
    }
    return null;
  }

  /// The properties of the paragraph (`w:pPr`), as given directly on it.
  WoParagraphProperties get properties => WoParagraphProperties._(this);

  /// The content of the paragraph: runs, hyperlinks and other elements.
  List<WoInline> get inlines => <WoInline>[
        for (final XmlElement element in _element.childElements)
          if (!_isW(element, 'pPr')) WoInline._wrap(document, element),
      ];

  /// All runs whose text is part of the paragraph, in order: also runs in
  /// hyperlinks, simple fields, smart tags, inserted revisions and content
  /// controls; not runs of deleted revisions.
  List<WoRun> get runs => <WoRun>[for (final XmlElement r in _runElements(_element)) WoRun._(document, r)];

  /// The text of the paragraph (see [WoRun.text]).
  String get text => runs.map((WoRun r) => r.text).join();

  /// The fields that begin and end in the paragraph, also fields in fields,
  /// in the order in which they begin.
  List<WoField> get fields => _FieldReader().read(document, _element);

  static Iterable<XmlElement> _runElements(XmlElement parent) sync* {
    for (final XmlElement element in _inlineElements(parent)) {
      if (element.name.local == 'r') {
        yield element;
      } else {
        yield* _runElements(element);
      }
    }
  }

  // The runs in [parent] and the elements that hold runs.
  static Iterable<XmlElement> _inlineElements(XmlElement parent) sync* {
    for (final XmlElement element in parent.childElements) {
      if (element.name.namespaceUri != woNsW) {
        continue;
      }
      switch (element.name.local) {
        case 'r' || 'hyperlink' || 'fldSimple' || 'smartTag' || 'ins' || 'customXml' || 'moveTo' || 'dir' || 'bdo':
          yield element;
        case 'sdt':
          final XmlElement? content = _childW(element, 'sdtContent');
          if (content != null) {
            yield content;
          }
      }
    }
  }
}

/// Content of a paragraph: a [WoRun], a [WoHyperlink] or another element.
/// Equal inlines wrap the same element.
sealed class WoInline {
  WoInline._(this.document, this._element);

  static WoInline _wrap(WoDocument document, XmlElement element) {
    if (_isW(element, 'r')) {
      return WoRun._(document, element);
    }
    if (_isW(element, 'hyperlink')) {
      return WoHyperlink._(document, element);
    }
    return WoOtherInline._(document, element);
  }

  /// The document.
  final WoDocument document;

  final XmlElement _element;

  @override
  bool operator ==(Object other) => other is WoInline && identical(other._element, _element);

  @override
  int get hashCode => identityHashCode(_element);
}

/// Inline content the model does not know (bookmarks, fields, revisions,
/// comments, math, ...). It is kept as it is.
final class WoOtherInline extends WoInline {
  WoOtherInline._(super.document, super.element) : super._();

  /// The name of the element (`w:bookmarkStart`).
  String get elementName => _element.name.qualified;
}

/// A hyperlink (`w:hyperlink`) with its runs.
final class WoHyperlink extends WoInline {
  WoHyperlink._(super.document, super.element) : super._();

  /// The runs of the link text.
  List<WoRun> get runs => <WoRun>[
        for (final XmlElement r in WoParagraph._runElements(_element)) WoRun._(document, r),
      ];

  /// The target outside the document (a URL), or null for a link inside it.
  String? get url {
    final String? id = _attribute(_element, 'id', woNsR)?.value;
    if (id == null) {
      return null;
    }
    for (final WoRelationship rel in document.package.relationshipsOf(document._partOf(_element))) {
      if (rel.id == id) {
        return rel.target;
      }
    }
    return null;
  }

  /// The bookmark inside the document the link goes to (`w:anchor`), or
  /// null.
  String? get anchor => _attrW(_element, 'anchor');
}

/// An object in the text of a run ([WoRun.objects]): what it is
/// (`drawing`, `pict`, `object`, `sym`, `footnoteReference`,
/// `endnoteReference`; in notes `footnoteRef`, `endnoteRef` for their number
/// and `separator`, `continuationSeparator`), its size in twips if known, and where it stands if
/// it floats (an anchored drawing or an absolutely positioned VML shape: not
/// part of the line; null for all others). [picture] is the image if it is a picture, [shape] what is
/// drawn of a shape, a text box or a group. The size is that
/// of the box in the text: of a picture on its side
/// ([WoPicture.isSideways], [WoShape.isSideways]), the height of the image is the width.
typedef WoObject = ({String kind, int? width, int? height, WoFloating? floating, WoPicture? picture, WoShape? shape});

/// A run (`w:r`): text with the same character formatting.
final class WoRun extends WoInline {
  WoRun._(super.document, super.element) : super._();

  /// The properties of the run (`w:rPr`), as given directly on it.
  WoRunProperties get properties => WoRunProperties._(this);

  /// The text of the run: `w:t`, a tab as `\t`, a line break (`w:br`,
  /// `w:cr`) as `\n`, a page break as `\f` and a column break
  /// as U+000E (as in Word), non-breaking and soft hyphens as U+2011 and U+00AD,
  /// and [woObjectCharacter] for drawings, symbols, footnote and endnote
  /// references and other objects. Field codes and deleted text are not
  /// part of it.
  String get text => _textOf(_element);

  static String _textOf(XmlElement run) {
    final StringBuffer buffer = StringBuffer();
    for (final XmlElement element in run.childElements) {
      buffer.write(_textOfElement(element));
    }
    return buffer.toString();
  }

  // The text of an [element] of a run.
  static String _textOfElement(XmlElement element) {
    if (element.name.namespaceUri != woNsW) {
      return element.name.local == 'AlternateContent' ? woObjectCharacter : '';
    }
    return switch (element.name.local) {
      't' => element.innerText,
      'tab' || 'ptab' => '\t',
      'br' => switch (_attrW(element, 'type')) { 'page' => '\f', 'column' => '\x0E', _ => '\n' },
      'cr' => '\n',
      'noBreakHyphen' => '\u2011',
      'softHyphen' => '\u00AD',
      'drawing' || 'pict' || 'object' || 'sym' || //
      'footnoteReference' || 'endnoteReference' || 'footnoteRef' || 'endnoteRef' || //
      'separator' || 'continuationSeparator' => woObjectCharacter,
      _ => '',
    };
  }

  /// The objects of the run, one for each [woObjectCharacter] in [text], in
  /// the same order: drawings with their size (`wp:extent` of an inline or
  /// anchored drawing, the `width` and `height` of the style of a VML
  /// shape), and objects without a size (symbols, footnote references, …).
  List<WoObject> get objects {
    final List<WoObject> result = <WoObject>[];
    for (final XmlElement element in _element.childElements) {
      final String local = element.name.local;
      if (element.name.namespaceUri != woNsW) {
        if (local == 'AlternateContent') result.add(_objectOf(document, 'drawing', element));
        continue;
      }
      switch (local) {
        case 'drawing' || 'pict' || 'object':
          result.add(_objectOf(document, local, element));
        case 'sym' || 'footnoteReference' || 'endnoteReference' || 'footnoteRef' || 'endnoteRef' || //
              'separator' || 'continuationSeparator':
          result.add((kind: local, width: null, height: null, floating: null, picture: null, shape: null));
      }
    }
    return result;
  }

  static const String _nsWp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';

  // The size of a drawing or VML shape in [element]; the first one found
  // (in mc:AlternateContent the choice comes before the fallback).
  static WoObject _objectOf(WoDocument document, String kind, XmlElement element) {
    for (final XmlElement e in element.descendantElements) {
      final String local = e.name.local;
      if (e.name.namespaceUri == _nsWp && (local == 'inline' || local == 'anchor')) {
        XmlElement? extent;
        for (final XmlElement c in e.childElements) {
          if (c.name.namespaceUri == _nsWp && c.name.local == 'extent') extent = c;
        }
        // 635 EMU are one twip
        final int? cx = _int(extent?.getAttribute('cx'));
        final int? cy = _int(extent?.getAttribute('cy'));
        final int? width = cx == null ? null : (cx + 317) ~/ 635;
        final int? height = cy == null ? null : (cy + 317) ~/ 635;
        final WoPicture? picture = document._pictureIn(e);
        final WoShape? shape = picture != null ? null : WoShape._ofDrawing(document, e, width, height);
        final bool sideways = picture?.isSideways ?? shape?.isSideways ?? false;
        return (
          kind: kind,
          width: sideways ? height : width,
          height: sideways ? width : height,
          floating: local == 'anchor' ? WoFloating._ofAnchor(e) : null,
          picture: picture,
          shape: shape,
        );
      }
      final String? style = e.getAttribute('style');
      if (style != null && style.contains('width') && style.contains('height')) {
        final int? width = _cssLength(style, 'width');
        final int? height = _cssLength(style, 'height');
        if (width != null && height != null) {
          final bool floating = style.contains('position:absolute') && !style.contains('mso-position-horizontal-relative:char');
          final String? id = _attribute(_childNs(e, _nsVml, 'imagedata') ?? e, 'id', woNsR)?.value;
          final String? part = document._imagePart(e, id);
          final WoShape? shape = part == null ? WoShape._ofVml(document, e, width, height) : null;
          final bool sideways = shape?.isSideways ?? false;
          return (
            kind: kind,
            width: sideways ? height : width,
            height: sideways ? width : height,
            floating: floating ? WoFloating._ofStyle(style, e) : null,
            picture: part == null ? null : WoPicture._(part),
            shape: shape,
          );
        }
      }
    }
    return (kind: kind, width: null, height: null, floating: null, picture: null, shape: null);
  }

  // A length of a CSS style of VML (`width:72pt`) in twips.
  static int? _cssLength(String style, String property) {
    final RegExpMatch? m = RegExp('(?:^|;)\\s*$property\\s*:\\s*(-?[0-9.]+)\\s*(pt|in|cm|mm|px)?').firstMatch(style);
    if (m == null) return null;
    final double? value = double.tryParse(m.group(1)!);
    if (value == null) return null;
    final double twips = switch (m.group(2)) {
      'in' => value * 1440,
      'cm' => value * 1440 / 2.54,
      'mm' => value * 144 / 2.54,
      'px' => value * 15,
      _ => value * 20,
    };
    return twips.round();
  }

  static const Set<String> _textOnly = <String>{
    'rPr', 't', 'tab', 'br', 'cr', 'noBreakHyphen', 'softHyphen', 'lastRenderedPageBreak',
  };

  /// Whether the run has only text, tabs, line breaks and hyphens, so that
  /// setting [text] loses nothing.
  bool get isTextOnly => _element.childElements
      .every((XmlElement e) => e.name.namespaceUri == woNsW && _textOnly.contains(e.name.local));

  /// Replaces the text of the run, the reverse of the getter: `\t` becomes
  /// a tab, `\n` a line break, `\f` a page break, U+000E a
  /// column break, U+2011 and U+00AD a
  /// non-breaking and a soft hyphen. The properties stay. Throws a
  /// [WoDocxException] if the run has other content ([isTextOnly] is false),
  /// which would be lost, or if [value] holds [woObjectCharacter] or a
  /// character that XML 1.0 does not allow (other control characters, lone
  /// surrogates, U+FFFE, U+FFFF) or `\r` (which an XML parser turns into
  /// `\n`); nothing is changed then.
  set text(String value) {
    if (!isTextOnly) {
      throw const WoDocxException('the run has content other than text');
    }
    for (final int rune in value.runes) {
      if (rune != 0x0c && rune != 0x0e && (!_isXmlChar(rune) || rune == 0x0d || rune == 0xfffc)) {
        throw WoDocxException('character U+${rune.toRadixString(16).padLeft(4, '0')} cannot be run text');
      }
    }
    _element.children.removeWhere((XmlNode node) => node is XmlElement && !_isW(node, 'rPr'));
    final StringBuffer pending = StringBuffer();
    void flush() {
      if (pending.isEmpty) {
        return;
      }
      final String piece = pending.toString();
      final XmlElement t = _newW(_element, 't');
      if (piece.trim() != piece || piece.contains('  ')) {
        t.setAttribute('xml:space', 'preserve');
      }
      t.innerText = piece;
      _element.children.add(t);
      pending.clear();
    }

    for (final int rune in value.runes) {
      switch (rune) {
        case 0x09: // \t
          flush();
          _element.children.add(_newW(_element, 'tab'));
        case 0x0a: // \n
          flush();
          _element.children.add(_newW(_element, 'br'));
        case 0x0c: // \f
          flush();
          _element.children.add(_newW(_element, 'br')..attributes.add(_newAttrW(_element, 'type', 'page')));
        case 0x0e:
          flush();
          _element.children.add(_newW(_element, 'br')..attributes.add(_newAttrW(_element, 'type', 'column')));
        case 0x2011:
          flush();
          _element.children.add(_newW(_element, 'noBreakHyphen'));
        case 0xad:
          flush();
          _element.children.add(_newW(_element, 'softHyphen'));
        default:
          pending.write(String.fromCharCode(rune));
      }
    }
    flush();
    document._changed(_element);
  }
}

/// Whether XML 1.0 allows [rune] as a character (`Char` production).
bool _isXmlChar(int rune) =>
    rune == 0x09 ||
    rune == 0x0a ||
    rune == 0x0d ||
    (rune >= 0x20 && rune <= 0xd7ff) ||
    (rune >= 0xe000 && rune <= 0xfffd) ||
    (rune >= 0x10000 && rune <= 0x10ffff);
