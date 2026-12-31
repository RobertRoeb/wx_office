// Editing the image of a picture in the document, and finding the picture
// again while its image is edited elsewhere.

part of '../../wo_docx.dart';

/// Shows [image] in the picture at [offset] of [paragraph] in place of its
/// image. The picture keeps its size, its place, and how it is turned,
/// mirrored and cropped. An image with another number of pixels (a part was cut
/// off) makes it smaller or larger to the same degree. An SVG drawing of it is
/// replaced by that of [image] ([WoImageData.svg]), and left out if there is none: it would not
/// show the new image. Between two drawings their size counts, not the pixels of the images beside
/// them. Other pictures with the same image keep theirs.
/// Refused ([WoDocxException]) if there is no picture.
///
/// ```dart
/// document.apply(WoReplacePicture(paragraph, 3, WoImageData.read(png)!));
/// ```
final class WoReplacePicture extends WoEdit {
  /// Creates the edit.
  const WoReplacePicture(this.paragraph, this.offset, this.image);

  /// The paragraph.
  final WoParagraph paragraph;

  /// The place of the picture in the text (its [woObjectCharacter]).
  final int offset;

  /// The new image.
  final WoImageData image;
}

/// The pictures in the text of a document.
extension WoPictures on WoDocument {
  /// The picture at [offset] of [paragraph], null if there is none.
  WoPicture? pictureAt(WoParagraph paragraph, int offset) {
    final XmlElement? element = _objectAt(paragraph._element, offset);
    return element == null ? null : _objectPicture(element);
  }

  /// The object at [offset] of [paragraph] with its size, null if there is none.
  WoObject? objectAt(WoParagraph paragraph, int offset) {
    final XmlElement? element = _objectAt(paragraph._element, offset);
    return element == null || !_isObject(element) ? null : WoRun._objectOf(this, element.name.local, element);
  }

  static bool _isObject(XmlElement element) =>
      const <String>{'drawing', 'pict', 'object', 'AlternateContent'}.contains(element.name.local);

  // The element with the object at [offset] of the paragraph [p].
  XmlElement? _objectAt(XmlElement p, int offset) {
    for (final (XmlElement run, int start) in _runsWithStarts(p)) {
      int at = start;
      if (offset < at || offset >= at + _lengthOf(run)) continue;
      for (final XmlElement child in run.childElements) {
        if (at == offset && WoRun._textOfElement(child) == woObjectCharacter) return child;
        at += _lengthOf(child);
      }
    }
    return null;
  }

  WoPicture? _objectPicture(XmlElement element) =>
      _isObject(element) ? WoRun._objectOf(this, element.name.local, element).picture : null;

  // Changes the size of the DrawingML picture in [object]: that of its box
  // and that of the picture itself.
  void _scale(XmlElement object, double wider, double higher) {
    for (final XmlElement e in object.descendantElements) {
      final bool box = e.name.local == 'extent' && e.name.namespaceUri == WoRun._nsWp;
      final bool picture = e.name.local == 'ext' && e.name.namespaceUri == _woNsA && e.getAttribute('cx') != null;
      if (!box && !picture) continue;
      for (final (String name, double by) in <(String, double)>[('cx', wider), ('cy', higher)]) {
        final XmlAttribute? size = e.getAttributeNode(name);
        final int? value = int.tryParse(size?.value ?? '');
        if (value != null) size!.value = '${max(1, (value * by).round())}';
      }
    }
  }

  // Width and height of the image in [part], or [asDrawing] those of the drawing in [svgPart] if
  // there is one; null if it cannot be read.
  (double, double)? _sizeOf(String part, String? svgPart, {required bool asDrawing}) {
    final Uint8List? svg = svgPart == null ? null : package.bytesOf(svgPart);
    final WoSvgImage? drawing = svg != null && (asDrawing || svgPart == part) ? WoSvgImage.read(svg) : null;
    if (drawing != null) return (drawing.width, drawing.height);
    final Uint8List? bytes = package.bytesOf(part);
    final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
    if (image == null) return null;
    final double scale = asDrawing ? 96 / image.dpi : 1;
    return (image.width * scale, image.height * scale);
  }

  WoChange _replacePicture(WoReplacePicture edit) {
    final XmlElement p = edit.paragraph._element;
    final WoPicture? picture = pictureAt(edit.paragraph, edit.offset);
    if (picture == null) throw const WoDocxException('there is no picture');
    final String part = _partOf(p);
    final XmlElement blipNow = XmlDocument.parse(_blip(part, edit.image)).rootElement;
    final String id = _attribute(blipNow, 'embed', woNsR)!.value;
    // the ids of the image shown until now
    final Set<String> old = <String>{
      for (final WoRelationship r in package.relationshipsOf(part))
        if (!r.isExternal && (r.targetPart == picture.part || r.targetPart == picture.svgPart)) r.id,
    };
    final (double, double)? before = _sizeOf(picture.part, picture.svgPart, asDrawing: edit.image.svg != null);
    final WoSvgImage? drawing = edit.image.svg == null ? null : WoSvgImage.read(edit.image.svg!);
    final double wider = before == null ? 1 : (drawing?.width ?? edit.image.width) / before.$1;
    final double higher = before == null ? 1 : (drawing?.height ?? edit.image.height) / before.$2;
    return _record(edit, p, p, (List<XmlElement> working) {
      final XmlElement object = _objectAt(working.first, edit.offset)!;
      if (wider != 1 || higher != 1) _scale(object, wider, higher);
      for (final XmlElement e in object.descendantElements.toList()) {
        final bool blip = e.name.local == 'blip' && e.name.namespaceUri == _woNsA;
        if (!blip && !(e.name.local == 'imagedata' && e.name.namespaceUri == _nsVml)) continue;
        final XmlAttribute? shown = _attribute(e, blip ? 'embed' : 'id', woNsR);
        if (shown == null) {
          // (a drawing without an image beside it)
          final bool isDrawing = blip &&
              e.descendantElements.any((XmlElement s) =>
                  s.name.local == 'svgBlip' && old.contains(_attribute(s, 'embed', woNsR)?.value));
          if (!isDrawing) continue;
          e.attributes.add(_attribute(blipNow, 'embed', woNsR)!.copy());
        } else {
          if (!old.contains(shown.value)) continue;
          shown.value = id;
        }
        if (!blip) continue;
        // the same image in other forms, which Word would show instead: the
        // file it is linked to, an SVG image, the original of an effect
        e.attributes.removeWhere((XmlAttribute a) => a.name.local == 'link' && a.name.namespaceUri == woNsR);
        e.children.removeWhere((XmlNode n) => n is XmlElement && n.name.local == 'extLst');
        // (the prefix r of [blipNow], whatever the document calls it)
        if ((shown == null || edit.image.svg != null) && e.getAttribute('xmlns:r') == null) {
          e.attributes.add(blipNow.getAttributeNode('xmlns:r')!.copy());
        }
        for (final XmlElement drawing in blipNow.childElements) {
          e.children.add(drawing.copy());
        }
      }
      return (working, (0, edit.offset), (0, edit.offset + 1));
    });
  }
}

/// A picture of a document that is to be found again after the document has
/// changed: while its image is edited in another window.
///
/// ```dart
/// final WoPictureReference reference = WoPictureReference(document, paragraph, offset);
/// // later
/// final WoTextPoint? at = reference.find();
/// if (at != null) reference.replace(history.apply, image);
/// ```
final class WoPictureReference {
  /// Refers to the picture at [offset] of [paragraph]; throws a
  /// [WoDocxException] if there is none.
  WoPictureReference(this.document, WoParagraph paragraph, int offset) {
    final XmlElement? element = document._objectAt(paragraph._element, offset);
    final WoPicture? picture = element == null ? null : document._objectPicture(element);
    if (picture == null) throw const WoDocxException('there is no picture');
    _parts.add(picture.part);
    _id = _idOf(element!);
    _paraId = paragraph.paraId;
    _alone = _places().length == 1;
  }

  /// The document.
  final WoDocument document;

  // the images it has shown since then: undo brings an earlier one back
  final Set<String> _parts = <String>{};
  // its number (`wp:docPr`), which Word may have given twice
  late final String? _id;
  late final String? _paraId;
  // whether no other picture showed the same image
  late final bool _alone;

  static String? _idOf(XmlElement element) {
    for (final XmlElement e in element.descendantElements) {
      if (e.name.local == 'docPr' && e.name.namespaceUri == WoRun._nsWp) return e.getAttribute('id');
    }
    return null;
  }

  // The pictures that show one of the images.
  List<({WoTextPoint at, String? id})> _places() {
    final List<({WoTextPoint at, String? id})> result = <({WoTextPoint at, String? id})>[];
    for (final String part in document.storyParts) {
      for (final XmlElement p in document.package.xmlOf(part).rootElement.descendantElements) {
        if (!_isW(p, 'p') || p.ancestors.any((XmlNode a) => _isW(a, 'txbxContent'))) continue;
        for (final (XmlElement run, int start) in _runsWithStarts(p)) {
          int at = start;
          for (final XmlElement child in run.childElements) {
            final WoPicture? picture = document._objectPicture(child);
            if (picture != null && _parts.contains(picture.part)) {
              result.add((at: (paragraph: WoParagraph._(document, p), offset: at), id: _idOf(child)));
            }
            at += _lengthOf(child);
          }
        }
      }
    }
    return result;
  }

  /// Where the picture is now, null if it is not in the document any more.
  WoTextPoint? find() {
    final List<({WoTextPoint at, String? id})> places = _places();
    bool same(({WoTextPoint at, String? id}) p) => _id != null && p.id == _id;
    bool here(({WoTextPoint at, String? id}) p) => _paraId != null && p.at.paragraph.paraId == _paraId;
    final ({WoTextPoint at, String? id})? found = places.where((p) => same(p) && here(p)).firstOrNull ??
        places.where(same).firstOrNull ??
        // cut and pasted, which gives it another number
        (_alone && places.length == 1 ? places.single : null);
    return found?.at;
  }

  /// Shows [image] in the picture with [apply] (that of a `WoHistory`);
  /// returns null if the picture is not there any more.
  WoChange? replace(WoChange Function(WoEdit edit) apply, WoImageData image) {
    final WoTextPoint? at = find();
    if (at == null) return null;
    final WoChange change = apply(WoReplacePicture(at.paragraph, at.offset, image));
    _parts.add(document.pictureAt(change.caret.paragraph, at.offset)!.part);
    return change;
  }
}
