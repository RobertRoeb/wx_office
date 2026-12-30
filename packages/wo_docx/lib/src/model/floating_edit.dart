// Making pictures float, putting them back into the line, and moving them.

part of '../../wo_docx.dart';

/// Gives the picture at [offset] of [paragraph] another place: [floating], or
/// with null in the line of the text.
///
/// With [to] it is attached to another place in the text, in a paragraph
/// beside the first one (not in another table cell, header or note). What it
/// is attached to decides on which page it is.
///
/// Refused ([WoDocxException]) if there is no picture there, or one in the old
/// VML format.
///
/// ```dart
/// document.apply(WoPlacePicture(paragraph, 3, const WoFloating(wrap: WoWrap.square, y: 200)));
/// ```
final class WoPlacePicture extends WoEdit {
  /// Creates the edit.
  const WoPlacePicture(this.paragraph, this.offset, this.floating, {this.to});

  /// The paragraph.
  final WoParagraph paragraph;

  /// The place of the picture in the text (its [woObjectCharacter]).
  final int offset;

  /// Where it goes, null for in the line.
  final WoFloating? floating;

  /// The place in the text it is attached to from now on; null for where it
  /// is. In the same paragraph the offset counts as if it was still there.
  final WoTextPoint? to;
}

/// Gives the picture at [offset] of [paragraph] the size [width] x [height] in
/// twips, as it is shown (of a picture turned on its side, that of its box).
/// Refused ([WoDocxException]) where [WoPlacePicture] is.
final class WoResizePicture extends WoEdit {
  /// Creates the edit.
  const WoResizePicture(this.paragraph, this.offset, this.width, this.height);

  /// The paragraph.
  final WoParagraph paragraph;

  /// The place of the picture in the text (its [woObjectCharacter]).
  final int offset;

  /// The new width.
  final int width;

  /// The new height.
  final int height;
}

/// Gives the floating object at [offset] of [paragraph], also a shape, its
/// place [zOrder] among the others ([WoFloating.zOrder]). Refused
/// ([WoDocxException]) if there is none.
final class WoOrderObject extends WoEdit {
  /// Creates the edit.
  const WoOrderObject(this.paragraph, this.offset, this.zOrder);

  /// The paragraph.
  final WoParagraph paragraph;

  /// The place of the object in the text (its [woObjectCharacter]).
  final int offset;

  /// The new place; not negative.
  final int zOrder;
}

/// Whether pictures can be given another place.
extension WoPicturePlaces on WoDocument {
  /// Whether [WoPlacePicture] can be used for the object at [offset] of
  /// [paragraph].
  bool canPlacePicture(WoParagraph paragraph, int offset) {
    final XmlElement? object = _objectAt(paragraph._element, offset);
    return object != null && _objectPicture(object) != null && _boxOf(object) != null;
  }

  // The `wp:inline` or `wp:anchor` of an object, null for VML.
  static XmlElement? _boxOf(XmlElement object) => object.descendantElements
      .where((XmlElement e) =>
          e.name.namespaceUri == WoRun._nsWp && (e.name.local == 'inline' || e.name.local == 'anchor'))
      .firstOrNull;

  // Puts the place of the picture in [object] into its XML; [height] is the
  // `relativeHeight` where [floating] gives none.
  static void _place(XmlElement object, WoFloating? floating, {int height = 1}) {
    final XmlElement old = _boxOf(object)!;
    final XmlElement box = floating == null
        ? XmlDocument.parse('<wp:inline xmlns:wp="${WoRun._nsWp}" distT="0" distB="0" distL="0" distR="0"/>').rootElement
        : floating._toAnchor(height);
    // attributes of others, as wp14:anchorId, with their namespaces; that the
    // picture is locked
    for (final XmlAttribute a in old.attributes) {
      final bool kept = a.name.prefix != null && a.name.qualified != 'xmlns:wp' || a.name.qualified == 'xmlns';
      if (kept || floating != null && const <String>{'locked', 'layoutInCell', 'allowOverlap', 'hidden'}.contains(a.name.local)) {
        box.attributes
          ..removeWhere((XmlAttribute b) => b.name.qualified == a.name.qualified)
          ..add(a.copy());
      }
    }
    // what stays comes in the order of the schema: extent, effectExtent, the
    // wrapping, docPr, …
    final List<XmlNode> rest = <XmlNode>[
      for (final XmlNode n in old.children)
        if (n is XmlElement && !_isPlace(n, inline: floating == null)) n.copy(),
    ];
    final XmlElement? wrapping = old.childElements.where(_isWrapping).firstOrNull;
    XmlElement? newWrapping = box.childElements.where(_isWrapping).firstOrNull;
    if (newWrapping != null) {
      final WoFloating? before = old.name.local == 'anchor' ? WoFloating._ofAnchor(old) : null;
      if (wrapping != null && before!.wrap == floating!.wrap && before.wrapSide == floating.wrapSide &&
          before.distances == floating.distances) {
        newWrapping.parent!.children.remove(newWrapping);
        newWrapping = wrapping.copy(); // with its outline
      } else {
        newWrapping.parent!.children.remove(newWrapping);
      }
    }
    int at = 0;
    while (at < rest.length && const <String>{'extent', 'effectExtent'}.contains((rest[at] as XmlElement).name.local)) {
      at++;
    }
    box.children.addAll(<XmlNode>[...rest.take(at), ?newWrapping, ...rest.skip(at)]);
    old.parent!.children[old.parent!.children.indexOf(old)] = box.copy();
  }

  static bool _isWrapping(XmlElement e) => e.name.namespaceUri == WoRun._nsWp && e.name.local.startsWith('wrap');

  // Whether [e] in an anchor says where it is; [inline]: or belongs only to
  // floating objects.
  static bool _isPlace(XmlElement e, {required bool inline}) =>
      _isWrapping(e) ||
      e.name.namespaceUri == WoRun._nsWp && const <String>{'simplePos', 'positionH', 'positionV'}.contains(e.name.local) ||
      e.name.local == 'AlternateContent' &&
          e.descendantElements.any((XmlElement p) => p.name.local == 'positionH' || p.name.local == 'positionV') ||
      inline && (e.name.local == 'sizeRelH' || e.name.local == 'sizeRelV');

  WoChange _resizePicture(WoResizePicture edit) {
    final XmlElement p = edit.paragraph._element;
    final WoObject? o = objectAt(edit.paragraph, edit.offset);
    final int? width = o?.width;
    final int? height = o?.height;
    if (!canPlacePicture(edit.paragraph, edit.offset) || width == null || height == null || width < 1 || height < 1) {
      throw const WoDocxException('there is no picture whose size can be changed');
    }
    if (edit.width < 1 || edit.height < 1) throw const WoDocxException('a picture needs a size');
    double wider = edit.width / width;
    double higher = edit.height / height;
    // (the file has the size of the picture before it is turned)
    if (o!.picture!.isSideways) (wider, higher) = (higher, wider);
    return _record(edit, p, p, (List<XmlElement> working) {
      _scale(_objectAt(working.first, edit.offset)!, wider, higher);
      return (working, (0, edit.offset), (0, edit.offset + 1));
    });
  }

  WoChange _orderObject(WoOrderObject edit) {
    final XmlElement p = edit.paragraph._element;
    if (objectAt(edit.paragraph, edit.offset)?.floating == null || edit.zOrder < 0) {
      throw const WoDocxException('there is no floating object');
    }
    return _record(edit, p, p, (List<XmlElement> working) {
      final XmlElement object = _objectAt(working.first, edit.offset)!;
      final XmlElement? box = _boxOf(object);
      if (box != null) {
        box.setAttribute('relativeHeight', '${edit.zOrder}');
      } else {
        // VML: the first shape with a place
        final RegExp zIndex = RegExp(r'(^|;)\s*z-index\s*:\s*(-?)[^;]*');
        for (final XmlElement e in object.descendantElements) {
          final XmlAttribute? style = e.getAttributeNode('style');
          if (style == null || !style.value.contains('position:absolute')) continue;
          // (a negative one is behind the text)
          final bool behind = zIndex.firstMatch(style.value)?.group(2) == '-';
          final String order = 'z-index:${behind ? min(-1, edit.zOrder - WoFloating._vmlBehind) : edit.zOrder}';
          style.value = zIndex.hasMatch(style.value)
              ? style.value.replaceFirstMapped(zIndex, (Match m) => '${m[1]}$order')
              : '${style.value};$order';
          break;
        }
      }
      return (working, (0, edit.offset), (0, edit.offset + 1));
    });
  }

  WoChange _placePicture(WoPlacePicture edit) {
    final XmlElement p = edit.paragraph._element;
    if (!canPlacePicture(edit.paragraph, edit.offset)) throw const WoDocxException('there is no picture that can be moved');
    int height = 1;
    if (edit.floating?.zOrder == 0) {
      for (final XmlElement e in _rootOf(p)!.descendantElements) {
        if (e.name.local != 'anchor' || e.name.namespaceUri != WoRun._nsWp) continue;
        height = max(height, (_int(e.getAttribute('relativeHeight')) ?? 0) + 1);
      }
    }
    final WoTextPoint? to = edit.to;
    final XmlElement q = to?.paragraph._element ?? p;
    if (to != null) _checkOffset(q, to.offset);
    final XmlNode? parent = p.parent;
    if (parent is! XmlElement || !identical(parent, q.parent)) {
      throw const WoDocxException('the picture cannot be attached to a paragraph elsewhere');
    }
    final bool down = parent.children.indexOf(p) <= parent.children.indexOf(q);
    return _record(edit, down ? p : q, down ? q : p, (List<XmlElement> working) {
      final int from = down ? 0 : working.length - 1;
      final int target = down ? working.length - 1 : 0;
      final XmlElement object = _objectAt(working[from], edit.offset)!;
      _place(object, edit.floating, height: height);
      if (to == null) return (working, (0, edit.offset), (0, edit.offset + 1));
      // a run of its own, with the formatting of the one it was in
      final XmlElement run = object.parent! as XmlElement;
      final XmlElement moved = _newW(run, 'r');
      final XmlElement? rPr = _childW(run, 'rPr');
      if (rPr != null) moved.children.add(rPr.copy());
      run.children.remove(object);
      if (run.childElements.every((XmlElement e) => _isW(e, 'rPr'))) run.parent!.children.remove(run);
      moved.children.add(object);
      final int offset = from == target && to.offset > edit.offset ? to.offset - 1 : to.offset;
      _insertRun(working[target], offset, moved);
      return (working, (from, edit.offset), (target, offset + 1));
    });
  }

  // Puts [run] at [offset] of [p]: before the first run that begins there, or
  // at the end. In the first level of the paragraph, so that it does not
  // become part of a link.
  static void _insertRun(XmlElement p, int offset, XmlElement run) {
    if (offset == 0) {
      final XmlElement? pPr = _childW(p, 'pPr');
      p.children.insert(pPr == null ? 0 : p.children.indexOf(pPr) + 1, run);
      return;
    }
    _splitRunAt(p, offset);
    for (final (XmlElement r, int start) in _runsWithStarts(p)) {
      if (start < offset) continue;
      XmlNode top = r;
      while (!identical(top.parent, p)) {
        top = top.parent!;
      }
      p.children.insert(p.children.indexOf(top), run);
      return;
    }
    p.children.add(run);
  }
}
