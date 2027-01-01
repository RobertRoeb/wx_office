// The text in text boxes and other shapes as text of the document: where it
// is, and what an edit in it needs besides the change itself.

part of '../../wo_docx.dart';

/// The text of a text box or another shape (`w:txbxContent`). Two are equal if
/// they stand for the same text.
final class WoTextBox extends WoBlockContainer {
  WoTextBox._(super.document, super.container) : super._();

  @override
  bool operator ==(Object other) => other is WoTextBox && identical(other._container, _container);

  @override
  int get hashCode => identityHashCode(_container);
}

/// Finding text in text boxes.
///
/// The text of a text box is not part of [WoDocument.paragraphs]: it belongs
/// to the shape, which is one character ([woObjectCharacter]) of the paragraph
/// it is attached to. All edits take its paragraphs, too.
///
/// ```dart
/// final WoTextBox? box = document.textBoxOf(paragraph);
/// if (box != null) {
///   final WoTextPoint? shape = document.shapeOf(box); // in the text around it
/// }
/// ```
extension WoTextBoxes on WoDocument {
  /// The text box that [paragraph] is in (the innermost one), null for other
  /// text.
  WoTextBox? textBoxOf(WoParagraph paragraph) {
    final XmlElement? content = _textBoxAround(paragraph._element.parent);
    return content == null ? null : WoTextBox._(this, content);
  }

  /// The place of the shape with the text [box]: the paragraph it is attached
  /// to and its offset there. Null if it is not in the text any more.
  WoTextPoint? shapeOf(WoTextBox box) {
    XmlNode? below = box._container;
    XmlNode? node = below.parent;
    while (node is XmlElement && !_isW(node, 'r')) {
      below = node;
      node = node.parent;
    }
    if (node is! XmlElement) return null;
    final XmlElement run = node;
    XmlNode? p = run.parent;
    while (p is XmlElement && !_isW(p, 'p')) {
      p = p.parent;
    }
    if (p is! XmlElement || _rootOf(p) == null) return null;
    for (final (XmlElement r, int start) in _runsWithStarts(p)) {
      if (!identical(r, run)) continue;
      int offset = start;
      for (final XmlNode child in run.children) {
        if (identical(child, below)) return (paragraph: WoParagraph._(this, p), offset: offset);
        offset += _lengthOf(child);
      }
    }
    return null;
  }

  /// [paragraphs], each followed by those in its text boxes.
  Iterable<WoParagraph> withTextBoxes(Iterable<WoParagraph> paragraphs) sync* {
    for (final WoParagraph paragraph in paragraphs) {
      yield paragraph;
      for (final XmlElement run in WoParagraph._runElements(paragraph._element)) {
        for (final XmlElement content in _textBoxesIn(run)) {
          yield* withTextBoxes(WoTextBox._(this, content).paragraphs);
        }
      }
    }
  }

  /// Whether [paragraph] is still part of the document: an edit replaces the
  /// paragraphs it changes, and with one those in its text boxes.
  bool hasParagraph(WoParagraph paragraph) {
    final XmlElement? root = _rootOf(paragraph._element);
    return root != null &&
        (identical(root, _root) ||
            storyParts.any((String part) => package.isXmlParsed(part) && identical(package.xmlOf(part).rootElement, root)));
  }

  /// The height of the shape with the text [box] in twips if it is always as
  /// high as its text needs (`a:spAutoFit`) and [WoFitTextBox] can change it, else
  /// null. (Not in groups, for shapes on their side and text that runs up or
  /// down, and for shapes in VML.)
  double? fittedHeightOf(WoTextBox box) {
    final ({XmlElement extent, XmlElement size})? heights = _fittedHeights(box);
    final double? emu = double.tryParse(heights?.size.getAttribute('cy') ?? '');
    return emu == null ? null : emu / _emuPerTwip;
  }

  /// The height in twips that the shape with the text [box] gets for a text
  /// [height] twips high, if it follows its text ([fittedHeightOf]), else null.
  /// The margins, the line, and what the outline leaves free (an ellipse: about 70 %)
  /// are counted, as in Word.
  int? fittedHeightFor(WoTextBox box, int height) {
    final double? now = fittedHeightOf(box);
    final double? width = double.tryParse(_fittedHeights(box)?.size.getAttribute('cx') ?? '');
    if (now == null || width == null) return null;
    final XmlElement shape = box._container.parent!.parent! as XmlElement;
    final _ShapeLine? line =
        _ShapeReader(this, <WoShapePart>[])._line(_childNs(_childNs(shape, _nsShape, 'spPr'), _woNsA, 'ln'), _childNs(shape, _nsShape, 'style'));
    final double needed = height + (line?.width ?? 0);
    bool isEnough(int h) =>
        (WoShape._(this, shape, (width / _emuPerTwip).round(), h)
                .parts
                .where((WoShapePart p) => p.text?.isTextOf(box) ?? false)
                .firstOrNull
                ?.height ??
            needed) >=
        needed - 0.01;
    // the smallest one that is enough
    int low = needed.ceil() - 1, high = needed.ceil() + 200;
    while (!isEnough(high) && high < 100000) {
      low = high;
      high *= 2;
    }
    while (high - low > 1) {
      final int middle = (low + high) ~/ 2;
      if (isEnough(middle)) {
        high = middle;
      } else {
        low = middle;
      }
    }
    return high;
  }

  ({XmlElement extent, XmlElement size})? _fittedHeights(WoTextBox box) {
    final XmlNode? shape = box._container.parent?.parent;
    if (shape is! XmlElement || shape.name.local != 'wsp') return null;
    final XmlElement? body = _childNs(shape, _nsShape, 'bodyPr');
    if (_childNs(body, _woNsA, 'spAutoFit') == null) return null;
    if (!const <String?>{null, 'horz'}.contains(body?.getAttribute('vert'))) return null;
    final XmlElement? xfrm = _xfrmOf(shape);
    if (WoPicture._isSideways(_rotationOf(xfrm))) return null;
    final XmlNode? data = shape.parent;
    final XmlNode? object = data?.parent?.parent;
    if (data is! XmlElement || data.name.local != 'graphicData' || object is! XmlElement) return null;
    final XmlElement? extent = object.childElements.where((XmlElement e) => e.name.local == 'extent').firstOrNull;
    final XmlElement? size = _childNs(xfrm, _woNsA, 'ext');
    return extent == null || size == null ? null : (extent: extent, size: size);
  }

  // The changes that an edit inside a text box brings with it. Word keeps the
  // text twice, for programs that do not know the shape (`mc:Fallback`): that
  // copy is made the same.
  void _updateFallback(WoChange change) {
    final WoChange? copy = _fallbackOf(change);
    if (copy != null) change._then.add(copy);
  }

  WoChange? _fallbackOf(WoChange change) {
    final XmlElement? content = _textBoxAround(change._parent);
    final XmlElement? other = content == null ? null : _otherTextBox(content);
    if (content == null || other == null) return null;
    return _replaceNodes(change.edit, other, 0, other.children.toList(),
        <XmlNode>[for (final XmlNode n in content.children) n.copy()], change.caret);
  }

  // Puts [after] in the place of [before], children of [parent] from [start]
  // on.
  WoChange _replaceNodes(WoEdit edit, XmlElement parent, int start, List<XmlNode> before, List<XmlNode> after,
      WoTextPoint caret, {List<WoChange>? also, WoTextPoint? undone}) {
    parent.children.removeRange(start, start + before.length);
    parent.children.insertAll(start, after);
    _changed(parent);
    return WoChange._(this, edit, parent, start, before, after, (0, 0), (0, 0),
        fixedCaret: caret, undoneCaret: undone, also: also);
  }

  WoChange _fitTextBox(WoFitTextBox edit) {
    final WoTextBox? box = textBoxOf(edit.caret.paragraph);
    final ({XmlElement extent, XmlElement size})? heights = box == null ? null : _fittedHeights(box);
    if (box == null || heights == null || edit.height < 1) {
      throw const WoDocxException('the text box does not follow its text');
    }
    WoChange replace(XmlElement element, void Function(XmlElement copy) change, {List<WoChange>? also}) {
      final XmlElement parent = element.parent! as XmlElement;
      final XmlElement copy = element.copy();
      change(copy);
      return _replaceNodes(edit, parent, parent.children.indexOf(element), <XmlNode>[element], <XmlNode>[copy], edit.caret,
          also: also);
    }

    final String height = '${edit.height * _emuPerTwip}';
    final List<WoChange> also = <WoChange>[
      replace(heights.extent, (XmlElement e) => e.setAttribute('cy', height)),
    ];
    final XmlElement? choice = _choiceAround(box._container);
    final XmlElement? fallback = choice == null ? null : _childNs(choice.parent! as XmlElement, woNsMc, 'Fallback');
    if (fallback != null && _textBoxesIn(fallback).length == 1) {
      also.add(replace(fallback, (XmlElement copy) {
        final XmlNode? shape = _textBoxesIn(copy).first.parent?.parent;
        final String? style = shape is XmlElement ? shape.getAttribute('style') : null;
        if (style == null) return;
        (shape! as XmlElement).setAttribute(
            'style',
            style.replaceFirstMapped(RegExp(r'(^|;)(\s*height\s*:)[^;]*'),
                (Match m) => '${m[1]}${m[2]}${_ShapePath._short(edit.height / 20)}pt'));
      }));
    }
    return replace(heights.size, (XmlElement e) => e.setAttribute('cy', height), also: also);
  }
}

/// Makes the shape with the text box of [caret] [height] twips high, as it is
/// done for shapes that are as high as their text
/// ([WoTextBoxes.fittedHeightOf], which must not be null). [WoHistory.followUp]
/// applies it after edits.
final class WoFitTextBox extends WoEdit {
  /// Creates the edit.
  const WoFitTextBox(this.caret, this.height);

  /// Where the caret is: in the text box.
  final WoTextPoint caret;

  /// The height of the shape.
  final int height;
}

// The element with the text of the text box that [node] is in, or is.
XmlElement? _textBoxAround(XmlNode? node) {
  while (node is XmlElement) {
    if (_isW(node, 'txbxContent')) return node;
    node = node.parent;
  }
  return null;
}

// The `mc:Choice` that [content], the text of a text box, belongs to.
XmlElement? _choiceAround(XmlElement content) {
  XmlNode? node = content.parent;
  while (node is XmlElement && !_isW(node, 'r')) {
    if (node.name.local == 'Choice' && node.name.namespaceUri == woNsMc) {
      // (that of a shape in a group or canvas may be inside of another one)
      final XmlNode? outer = node.parent?.parent;
      if (outer is XmlElement && _isW(outer, 'r')) return node;
    }
    node = node.parent;
  }
  return null;
}

// The copy of [content], the text of a text box, for programs that do not know
// the shape.
XmlElement? _otherTextBox(XmlElement content) {
  final XmlElement? choice = _choiceAround(content);
  final XmlElement? fallback = choice == null ? null : _childNs(choice.parent! as XmlElement, woNsMc, 'Fallback');
  if (choice == null || fallback == null) return null;
  final List<XmlElement> shown = _textBoxesIn(choice).toList();
  final List<XmlElement> others = _textBoxesIn(fallback).toList();
  final int index = shown.indexWhere((XmlElement e) => identical(e, content));
  return index < 0 || shown.length != others.length ? null : others[index];
}

// The elements with the text of the text boxes in [element], without those in
// other text boxes and in the alternatives for older programs.
Iterable<XmlElement> _textBoxesIn(XmlElement element) sync* {
  for (final XmlElement e in element.childElements) {
    if (_isW(e, 'txbxContent')) {
      yield e;
    } else if (!(e.name.local == 'Fallback' && e.name.namespaceUri == woNsMc)) {
      yield* _textBoxesIn(e);
    }
  }
}
