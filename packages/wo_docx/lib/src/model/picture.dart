// Pictures: image files (their size, resolution and orientation, read from
// their headers), pictures in the text of a document, and making them.

part of '../../wo_docx.dart';

/// Relationship type of an image.
const String woRelImage = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/image';

const String _nsPicture = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
const String _nsVml = 'urn:schemas-microsoft-com:vml';

// English Metric Units per inch and per twip.
const int _emuPerInch = 914400;
const int _emuPerTwip = 635;
// The largest size of a picture: 22 inches, as in Word.
const int _maxPictureEmu = 22 * _emuPerInch;

/// The formats of images that can be put into a document.
enum WoImageFormat {
  /// PNG.
  png('image/png', 'png'),

  /// JPEG.
  jpeg('image/jpeg', 'jpeg'),

  /// GIF.
  gif('image/gif', 'gif'),

  /// Windows bitmap.
  bmp('image/bmp', 'bmp'),

  /// An SVG drawing without an image beside it, as some documents have them.
  /// [WoImageData.read] does not read it: see [WoImageData.withSvg].
  svg('image/svg+xml', 'svg');

  const WoImageFormat(this.contentType, this.extension);

  /// The content type.
  final String contentType;

  /// The file name extension used in a package.
  final String extension;
}

/// The contents of an image file with what its header says. The pixels are
/// not decoded.
///
/// ```dart
/// final WoImageData? image = WoImageData.read(await file.read());
/// if (image != null) document.apply(WoInsertFragment(p, 0, WoFragment.picture(image)));
/// ```
final class WoImageData {
  WoImageData._(this.bytes, this.format, this.width, this.height,
      {double? dpi, this.orientation = 1, this.components = 3, int orientationAt = -1, this.svg})
      : dpi = dpi != null && dpi >= 10 && dpi <= 10000 ? dpi : 96,
        _orientationAt = orientationAt;

  /// Reads the header of an image file; null if [bytes] are none of
  /// [WoImageFormat] or damaged.
  static WoImageData? read(Uint8List bytes) {
    final ByteData data = ByteData.sublistView(bytes);
    WoImageData? image;
    try {
      image = _png(bytes, data) ?? _jpeg(bytes, data) ?? _gif(bytes, data) ?? _bmp(bytes, data);
    } on ArgumentError {
      return null; // cut off (a RangeError, in browsers another ArgumentError)
    }
    return image == null || image.width <= 0 || image.height <= 0 ? null : image;
  }

  /// A PNG file of the pixels in [rgba] (four bytes each, row by row).
  factory WoImageData.fromPixels(int width, int height, Uint8List rgba) {
    if (width <= 0 || height <= 0 || rgba.length != width * height * 4) {
      throw ArgumentError('$width x $height pixels in ${rgba.length} bytes');
    }
    bool opaque = true;
    for (int i = 3; opaque && i < rgba.length; i += 4) {
      opaque = rgba[i] == 255;
    }
    final int size = opaque ? 3 : 4;
    // every row begins with its filter: the difference to the pixel before
    final Uint8List rows = Uint8List((width * size + 1) * height);
    int to = 0;
    for (int y = 0; y < height; y++) {
      rows[to++] = 1;
      for (int x = 0, from = y * width * 4; x < width; x++, from += 4) {
        for (int c = 0; c < size; c++) {
          rows[to++] = x == 0 ? rgba[from + c] : rgba[from + c] - rgba[from + c - 4];
        }
      }
    }
    final BytesBuilder out = BytesBuilder()..add(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    void chunk(String type, List<int> data) {
      final Uint8List whole = Uint8List(data.length + 12);
      final ByteData view = ByteData.sublistView(whole)..setUint32(0, data.length);
      whole
        ..setAll(4, ascii.encode(type))
        ..setAll(8, data);
      view.setUint32(data.length + 8, getCrc32(Uint8List.sublistView(whole, 4, data.length + 8)));
      out.add(whole);
    }

    final ByteData header = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8)
      ..setUint8(9, opaque ? 2 : 6);
    chunk('IHDR', header.buffer.asUint8List());
    chunk('IDAT', const ZLibEncoder().encode(rows));
    chunk('IEND', const <int>[]);
    return WoImageData._(out.takeBytes(), WoImageFormat.png, width, height);
  }

  /// This image as that of the drawing [svg]: both are written into the
  /// document, as Word does it, the image for programs that show no SVG. The
  /// picture gets the size of the drawing.
  ///
  /// ```dart
  /// final WoSvgImage svg = WoSvgImage.read(file)!;
  /// final WoImageData image = WoImageData.fromPixels(width, height, pixelsOf(svg)).withSvg(svg);
  /// ```
  WoImageData withSvg(WoSvgImage svg) =>
      WoImageData._(bytes, format, width, height, dpi: width * 96 / svg.width, svg: svg.file);

  // An image of a document: one of the [WoImageFormat]s that [read] knows, or a drawing
  // alone. [svg]: the drawing beside it.
  static WoImageData? _ofDocument(Uint8List bytes, [Uint8List? svg]) {
    final WoImageData? image = read(bytes);
    if (image != null) {
      return svg == null
          ? image
          : WoImageData._(image.bytes, image.format, image.width, image.height,
              dpi: image.dpi, orientation: image.orientation, components: image.components,
              orientationAt: image._orientationAt, svg: svg);
    }
    final WoSvgImage? drawing = WoSvgImage.read(bytes);
    return drawing == null
        ? null
        : WoImageData._(drawing.file, WoImageFormat.svg, max(1, drawing.width.round()), max(1, drawing.height.round()));
  }

  /// The file.
  final Uint8List bytes;

  /// The SVG file with the drawing that this is an image of, null if there is
  /// none ([withSvg]).
  final Uint8List? svg;

  /// Its format.
  final WoImageFormat format;

  /// Width in pixels, as stored (see [orientation]).
  final int width;

  /// Height in pixels, as stored.
  final int height;

  /// Pixels per inch; 96 if the file does not say.
  final double dpi;

  /// The EXIF orientation of a photo, 1 to 8: how it has to be turned to be
  /// upright (1: not at all; 6: by 90° clockwise).
  final int orientation;

  /// The colour components of a JPEG image: 1 (grey), 3 or 4 (CMYK).
  final int components;

  // where the orientation is in the file
  final int _orientationAt;

  /// The file for a decoder: with the [orientation] taken out, which some
  /// decoders respect and others do not. A document says itself how a
  /// picture is turned ([WoPicture.rotation]).
  Uint8List get bytesToDecode {
    if (orientation == 1) return bytes;
    final Uint8List copy = Uint8List.fromList(bytes);
    // 1 in either byte order
    final bool big = copy[_orientationAt] == 0;
    copy[_orientationAt] = big ? 0 : 1;
    copy[_orientationAt + 1] = big ? 1 : 0;
    return copy;
  }

  static bool _starts(Uint8List bytes, List<int> start, [int at = 0]) {
    if (bytes.length < at + start.length) return false;
    for (int i = 0; i < start.length; i++) {
      if (bytes[at + i] != start[i]) return false;
    }
    return true;
  }

  static WoImageData? _png(Uint8List bytes, ByteData data) {
    if (!_starts(bytes, const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return null;
    double? dpi;
    // the resolution comes before the pixels
    for (int at = 8; at + 12 <= bytes.length;) {
      final int length = data.getUint32(at);
      if (_starts(bytes, const <int>[0x49, 0x44, 0x41, 0x54], at + 4)) break; // IDAT
      if (_starts(bytes, const <int>[0x70, 0x48, 0x59, 0x73], at + 4) && data.getUint8(at + 16) == 1) {
        dpi = data.getUint32(at + 8) * 0.0254; // pHYs, pixels per metre
      }
      at += 12 + length;
    }
    return WoImageData._(bytes, WoImageFormat.png, data.getUint32(16), data.getUint32(20),
        dpi: dpi == null ? null : (dpi * 10).round() / 10);
  }

  static WoImageData? _gif(Uint8List bytes, ByteData data) {
    if (!_starts(bytes, const <int>[0x47, 0x49, 0x46, 0x38])) return null;
    return WoImageData._(bytes, WoImageFormat.gif, data.getUint16(6, Endian.little), data.getUint16(8, Endian.little));
  }

  static WoImageData? _bmp(Uint8List bytes, ByteData data) {
    if (!_starts(bytes, const <int>[0x42, 0x4D]) || data.getUint32(14, Endian.little) < 40) return null;
    final int perMetre = data.getInt32(38, Endian.little);
    return WoImageData._(
        bytes, WoImageFormat.bmp, data.getInt32(18, Endian.little), data.getInt32(22, Endian.little).abs(),
        dpi: perMetre > 0 ? perMetre * 0.0254 : null);
  }

  static WoImageData? _jpeg(Uint8List bytes, ByteData data) {
    if (!_starts(bytes, const <int>[0xFF, 0xD8, 0xFF])) return null;
    double? jfif;
    ({int orientation, int at, double? dpi})? exif;
    for (int at = 2; at + 4 <= bytes.length;) {
      if (bytes[at] != 0xFF) return null;
      final int marker = bytes[at + 1];
      if (marker == 0xFF) {
        at++; // filling
        continue;
      }
      if (marker == 0x01 || marker >= 0xD0 && marker <= 0xD8) {
        at += 2; // without contents
        continue;
      }
      if (marker == 0xDA || marker == 0xD9) return null; // the pixels, without a size before
      final int length = data.getUint16(at + 2);
      final int content = at + 4;
      if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
        return WoImageData._(bytes, WoImageFormat.jpeg, data.getUint16(content + 3), data.getUint16(content + 1),
            dpi: jfif ?? exif?.dpi,
            components: bytes[content + 5],
            orientation: exif?.orientation ?? 1,
            orientationAt: exif?.at ?? -1);
      }
      if (marker == 0xE0 && _starts(bytes, const <int>[0x4A, 0x46, 0x49, 0x46, 0], content)) {
        final int density = data.getUint16(content + 8);
        jfif = switch (bytes[content + 7]) { 1 => density.toDouble(), 2 => density * 2.54, _ => null };
      } else if (marker == 0xE1 && _starts(bytes, const <int>[0x45, 0x78, 0x69, 0x66, 0, 0], content)) {
        try {
          exif ??= _exif(data, content + 6, at + 2 + length);
        } on ArgumentError { // RangeError, or what browsers throw
          // damaged: the picture is as it is
        }
      }
      at += 2 + length;
    }
    return null;
  }

  // The orientation (and where it is) and the resolution in EXIF data.
  static ({int orientation, int at, double? dpi}) _exif(ByteData data, int start, int end) {
    final Endian endian = data.getUint16(start) == 0x4949 ? Endian.little : Endian.big;
    final int directory = start + data.getUint32(start + 4, endian);
    int orientation = 1;
    int at = -1;
    double? resolution;
    int unit = 2;
    final int count = data.getUint16(directory, endian);
    for (int i = 0; i < count; i++) {
      final int entry = directory + 2 + 12 * i;
      if (entry + 12 > end) break;
      switch (data.getUint16(entry, endian)) {
        case 0x0112:
          final int value = data.getUint16(entry + 8, endian);
          if (value >= 2 && value <= 8) {
            orientation = value;
            at = entry + 8;
          }
        case 0x011A:
          final int rational = start + data.getUint32(entry + 8, endian);
          final int denominator = data.getUint32(rational + 4, endian);
          if (denominator > 0) resolution = data.getUint32(rational, endian) / denominator;
        case 0x0128:
          unit = data.getUint16(entry + 8, endian);
      }
    }
    return (orientation: orientation, at: at, dpi: resolution == null ? null : unit == 3 ? resolution * 2.54 : resolution);
  }
}

/// A picture in a document ([WoObject.picture]): the image and how it is
/// shown in the box of the object.
final class WoPicture {
  const WoPicture._(this.part,
      {this.svgPart,
      this.rotation = 0,
      this.flipHorizontal = false,
      this.flipVertical = false,
      this.crop = (left: 0, top: 0, right: 0, bottom: 0)});

  /// The part with the image file ([WoDocxPackage.bytesOf]). Its contents do
  /// not change while the document is open.
  final String part;

  /// The part with the picture as an SVG drawing ([WoSvgImage]), null if there is
  /// none. Word keeps a PNG image of it beside it, which is [part]; without one
  /// [part] is the drawing.
  final String? svgPart;

  /// The rotation in degrees, clockwise (after flipping).
  final double rotation;

  /// Whether the image is mirrored left to right.
  final bool flipHorizontal;

  /// Whether the image is mirrored top to bottom.
  final bool flipVertical;

  /// What is cut off at the edges, as fractions of the size of the image
  /// (negative: empty space is added).
  final ({double left, double top, double right, double bottom}) crop;

  /// Whether the image is shown whole, not mirrored and not turned.
  bool get isPlain =>
      rotation == 0 &&
      !flipHorizontal &&
      !flipVertical &&
      crop == (left: 0.0, top: 0.0, right: 0.0, bottom: 0.0);

  /// Whether the picture lies on its side: the box of the object is as wide
  /// as the picture is high.
  bool get isSideways => _isSideways(rotation);

  /// The size of the whole image, before it is cropped and turned, if the box
  /// of the object is [width] x [height] (in any unit).
  ({double width, double height}) wholeSize(double width, double height) => (
        width: (isSideways ? height : width) / (1 - crop.left - crop.right),
        height: (isSideways ? width : height) / (1 - crop.top - crop.bottom),
      );

  // The same picture, neither turned nor mirrored.
  WoPicture get _upright => WoPicture._(part, svgPart: svgPart, crop: crop);

  static bool _isSideways(double rotation) {
    final double r = rotation % 180;
    return r >= 45 && r < 135;
  }

  @override
  bool operator ==(Object other) =>
      other is WoPicture &&
      other.part == part &&
      other.svgPart == svgPart &&
      other.rotation == rotation &&
      other.flipHorizontal == flipHorizontal &&
      other.flipVertical == flipVertical &&
      other.crop == crop;

  @override
  int get hashCode => Object.hash(part, svgPart, rotation, flipHorizontal, flipVertical, crop);
}

// A child element, whatever its prefix.
XmlElement? _childNs(XmlElement? parent, String uri, String local) {
  if (parent == null) return null;
  for (final XmlElement e in parent.childElements) {
    if (e.name.local == local && e.name.namespaceUri == uri) return e;
  }
  return null;
}

// The `pic:pic` of an inline or anchored drawing that is a single picture.
XmlElement? _picOf(XmlElement inline) =>
    _childNs(_childNs(_childNs(inline, _woNsA, 'graphic'), _woNsA, 'graphicData'), _nsPicture, 'pic');

extension on WoDocument {
  // The image part that the relationship [id] of the part of [element]
  // points to, null if it is not in the package.
  String? _imagePart(XmlElement element, String? id) {
    if (id == null) return null;
    for (final WoRelationship r in package.relationshipsOf(_partOf(element))) {
      if (r.id == id) return r.isExternal || !package.hasPart(r.targetPart) ? null : r.targetPart;
    }
    return null;
  }

  // The picture in an inline or anchored drawing.
  WoPicture? _pictureIn(XmlElement inline) => _pictureOf(_picOf(inline), inline);

  // The picture [pic] (`pic:pic`), or that of [fill] (`a:blipFill`), in the
  // part that [inline] is in.
  WoPicture? _pictureOf(XmlElement? pic, XmlElement inline, {XmlElement? fill}) {
    fill ??= _childNs(pic, _nsPicture, 'blipFill');
    final XmlElement? blip = _childNs(fill, _woNsA, 'blip');
    String? svg;
    for (final XmlElement e in _childNs(blip, _woNsA, 'extLst')?.descendantElements ?? const <XmlElement>[]) {
      if (e.name.local != 'svgBlip' || e.name.namespaceUri != _nsSvgBlip) continue;
      svg = _imagePart(inline, _attribute(e, 'embed', woNsR)?.value);
    }
    final String? part = _imagePart(inline, _attribute(blip ?? inline, 'embed', woNsR)?.value) ?? svg;
    if (part == null) return null;
    if (package.contentTypeOf(part) == 'image/svg+xml' || part.toLowerCase().endsWith('.svg')) svg ??= part;
    final XmlElement? xfrm = _childNs(_childNs(pic, _nsPicture, 'spPr'), _woNsA, 'xfrm');
    final XmlElement? rect = _childNs(fill, _woNsA, 'srcRect');
    bool flag(String name) => const <String>{'1', 'true'}.contains(xfrm?.getAttribute(name));
    double cut(String name) => (_int(rect?.getAttribute(name)) ?? 0) / 100000;
    final double left = cut('l'), top = cut('t'), right = cut('r'), bottom = cut('b');
    return WoPicture._(part,
        svgPart: svg,
        rotation: ((_int(xfrm?.getAttribute('rot')) ?? 0) / 60000) % 360,
        flipHorizontal: flag('flipH'),
        flipVertical: flag('flipV'),
        crop: left + right < 1 && top + bottom < 1
            ? (left: left, top: top, right: right, bottom: bottom)
            : (left: 0, top: 0, right: 0, bottom: 0));
  }

  // A picture ([object], of a drawing or VML shape) as fragments hold it:
  // a `w:drawing` with attributes only, whose image is in [images]. An
  // empty one if it is no picture.
  XmlElement _pictureForFragment(XmlElement context, XmlElement object, Map<String, WoImageData> images) {
    final XmlElement result = _newW(context, 'drawing');
    final WoObject o = WoRun._objectOf(this, 'drawing', object);
    final WoPicture? picture = o.picture;
    final int? width = o.width;
    final int? height = o.height;
    if (picture == null || width == null || height == null) return result;
    final String? svg = picture.svgPart == picture.part ? null : picture.svgPart;
    final String key = svg == null ? picture.part : '${picture.part} $svg';
    final WoImageData? image = images[key] ??
        WoImageData._ofDocument(package.bytesOf(picture.part)!, svg == null ? null : package.bytesOf(svg));
    if (image == null) return result;
    images[key] = image;
    String? description;
    String? id;
    for (final XmlElement e in object.descendantElements) {
      if (e.name.local == 'docPr') {
        description = e.getAttribute('descr');
        id = e.getAttribute('id');
        break;
      }
    }
    final ({double left, double top, double right, double bottom}) c = picture.crop;
    final String? place = o.floating?._asText;
    _setPicture(result, key,
        width: (picture.isSideways ? height : width) * _emuPerTwip,
        height: (picture.isSideways ? width : height) * _emuPerTwip,
        rotation: (picture.rotation * 60000).round(),
        flipHorizontal: picture.flipHorizontal,
        flipVertical: picture.flipVertical,
        crop: <double>[c.left, c.top, c.right, c.bottom].map((double v) => (v * 100000).round()).join(','),
        description: description,
        id: id,
        place: place != null && WoFloating._ofText(place) != null ? place : null);
    return result;
  }

  // Replaces the pictures of [fragment] in [block] (see
  // [_pictureForFragment]) by drawings of the part [part].
  void _placePictures(XmlElement block, WoFragment fragment, String part, ({int width, int height}) space,
      Set<int> placed) {
    final bool isNote = RegExp(r'(foot|end)notes\d*\.xml$').hasMatch(part);
    for (final XmlElement e in block.descendantElements.toList()) {
      if (!_isW(e, 'drawing')) continue;
      final WoImageData? image = fragment._images[_attrW(e, 'image')];
      if (image == null) {
        e.parent!.children.remove(e);
        continue;
      }
      int width = _int(_attrW(e, 'cx'))!;
      int height = _int(_attrW(e, 'cy'))!;
      final int rotation = _int(_attrW(e, 'rot')) ?? 0;
      final bool sideways = WoPicture._isSideways(rotation / 60000);
      if (fragment._fit) {
        // not wider than the text or the cell, not higher than the page
        int available = space.width;
        for (XmlNode? n = e; n is XmlElement; n = n.parent) {
          if (!_isW(n, 'tc')) continue;
          final XmlElement? tcPr = _childW(n, 'tcPr');
          available = max(360, (_int(_attrW(tcPr == null ? null : _childW(tcPr, 'tcW'), 'w')) ?? available) - 216);
          break;
        }
        final double scale = min(
            1.0,
            min(available * _emuPerTwip / (sideways ? height : width),
                space.height * _emuPerTwip / (sideways ? width : height)));
        width = max(1, (width * scale).floor());
        height = max(1, (height * scale).floor());
      }
      final XmlElement drawing = _drawing(e, _blip(part, image), width, height,
          rotation: rotation, sideways: sideways, placed: placed);
      // (Word has no floating pictures in notes)
      final WoFloating? floating = isNote ? null : WoFloating._ofText(_attrW(e, 'place') ?? '');
      if (floating != null) WoPicturePlaces._place(drawing, floating);
      e.parent!.children[e.parent!.children.indexOf(e)] = drawing;
    }
  }

  // The id of the relationship of [part] to the image, which is added to the
  // package if it is not there.
  String _imageRelationship(String part, WoImageData image) =>
      _mediaRelationship(part, image.bytes, image.format);

  // The `a:blip` with [image] for a drawing in [part]; an SVG drawing is an
  // extension of it.
  String _blip(String part, WoImageData image) {
    final String id = _imageRelationship(part, image);
    final String start = '<a:blip xmlns:a="$_woNsA" xmlns:r="$woNsR" r:embed="$id"';
    final Uint8List? svg = image.svg;
    return svg == null
        ? '$start/>'
        : '$start><a:extLst><a:ext uri="{96DAC541-7B7A-43D3-8B79-37D633B846F1}"><asvg:svgBlip xmlns:asvg="$_nsSvgBlip" '
            'r:embed="${_mediaRelationship(part, svg, WoImageFormat.svg)}"/></a:ext></a:extLst></a:blip>';
  }

  // The same for a file with the contents [file].
  String _mediaRelationship(String part, Uint8List file, WoImageFormat format) {
    String? target;
    int n = 1;
    for (final String name in package.partNames) {
      if (!name.startsWith('word/media/')) continue;
      if (name.toLowerCase().endsWith('.${format.extension}') || name.toLowerCase().endsWith('.jpg')) {
        final Uint8List bytes = package.bytesOf(name)!;
        if (identical(bytes, file) || _sameBytes(bytes, file)) {
          target = name;
          break;
        }
      }
    }
    if (target == null) {
      final Set<String> names = <String>{
        for (final String name in package.partNames) name.toLowerCase().replaceFirst(RegExp(r'\.[^./]*$'), ''),
      };
      while (names.contains('word/media/image$n')) {
        n++;
      }
      target = 'word/media/image$n.${format.extension}';
      package.addPart(target, file, contentType: format.contentType);
      _addedImages.add(target);
    }
    for (final WoRelationship r in package.relationshipsOf(part)) {
      if (r.type == woRelImage && !r.isExternal && r.targetPart == target) return r.id;
    }
    return package.addRelationship(part, woRelImage, target);
  }

  // A `w:drawing` with an inline picture, [model] being the one of the
  // fragment and [blip] its image ([_blip]).
  XmlElement _drawing(XmlElement model, String blip, int width, int height,
      {required int rotation, required bool sideways, required Set<int> placed}) {
    final List<String> crop = (_attrW(model, 'crop') ?? '').split(',');
    final String rect = crop.length == 4 && crop.any((String c) => c != '0')
        ? '<a:srcRect l="${crop[0]}" t="${crop[1]}" r="${crop[2]}" b="${crop[3]}"/>'
        : '';
    final String flip = <String>[
      if (_attrW(model, 'flipH') == '1') ' flipH="1"',
      if (_attrW(model, 'flipV') == '1') ' flipV="1"',
    ].join();
    // The size is that of the picture lying upright, also if it is on its
    // side; Word turns the box itself. (An effectExtent for what the turned
    // picture needs beyond it would be added to the height of the line.)
    final int id = _pictureId(_int(_attrW(model, 'id')), placed);
    final String description = _HtmlReader._escape(_attrW(model, 'descr') ?? '');
    final XmlElement parsed = XmlDocument.parse('<w:drawing xmlns:w="$woNsW">'
            '<wp:inline xmlns:wp="${WoRun._nsWp}" distT="0" distB="0" distL="0" distR="0">'
            '<wp:extent cx="$width" cy="$height"/><wp:effectExtent l="0" t="0" r="0" b="0"/>'
            '<wp:docPr id="$id" name="Picture $id"${description.isEmpty ? '' : ' descr="$description"'}/>'
            '<wp:cNvGraphicFramePr><a:graphicFrameLocks xmlns:a="$_woNsA" noChangeAspect="1"/></wp:cNvGraphicFramePr>'
            '<a:graphic xmlns:a="$_woNsA"><a:graphicData uri="$_nsPicture"><pic:pic xmlns:pic="$_nsPicture">'
            '<pic:nvPicPr><pic:cNvPr id="0" name="Picture"/><pic:cNvPicPr/></pic:nvPicPr>'
            '<pic:blipFill>$blip$rect<a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
            '<pic:spPr><a:xfrm${rotation == 0 ? '' : ' rot="$rotation"'}$flip><a:off x="0" y="0"/><a:ext cx="$width" cy="$height"/></a:xfrm>'
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
            '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing>')
        .rootElement;
    final XmlElement result = _newW(model, 'drawing');
    result.children.add(parsed.childElements.first.copy());
    return result;
  }

  // The number of a new picture: [wanted], that of the picture it was copied
  // from, if that one is gone. So a picture that is moved keeps its number,
  // and [WoPictureReference] finds it. [placed]: the numbers wanted by the
  // pictures inserted together with it.
  int _pictureId(int? wanted, Set<int> placed) {
    if (wanted != null && wanted > 0 && wanted <= 0x7FFFFFFF && placed.add(wanted)) {
      final String id = '$wanted';
      final bool isUsed = storyParts.any((String part) => package.xmlOf(part).rootElement.descendantElements.any(
          (XmlElement e) =>
              e.name.local == 'docPr' && e.name.namespaceUri == WoRun._nsWp && e.getAttribute('id') == id));
      if (!isUsed) return wanted;
    }
    return _random.nextInt(0x7FFFFFFE) + 1;
  }

  // The images added by edits that no picture shows any more (undone or
  // deleted): they are not saved.
  Set<String> _unusedImages() {
    if (_addedImages.isEmpty) return const <String>{};
    final Set<String> unused = <String>{..._addedImages};
    for (final String part in storyParts) {
      final Map<String, String> images = <String, String>{
        for (final WoRelationship r in package.relationshipsOf(part))
          if (!r.isExternal && unused.contains(r.targetPart)) r.id: r.targetPart,
      };
      if (images.isEmpty) continue;
      for (final XmlElement e in package.xmlOf(part).rootElement.descendantElements) {
        for (final XmlAttribute a in e.attributes) {
          if (a.name.namespaceUri == woNsR) unused.remove(images[a.value]);
        }
      }
    }
    return unused;
  }
}

// Writes the attributes of a picture in a fragment; sizes in EMU.
void _setPicture(XmlElement drawing, String key,
    {required int width,
    required int height,
    int rotation = 0,
    bool flipHorizontal = false,
    bool flipVertical = false,
    String crop = '0,0,0,0',
    String? description,
    String? id,
    String? place}) {
  for (final (String name, String value) in <(String, String)>[
    ('image', key),
    ('cx', '$width'),
    ('cy', '$height'),
    if (rotation != 0) ('rot', '$rotation'),
    if (flipHorizontal) ('flipH', '1'),
    if (flipVertical) ('flipV', '1'),
    if (crop != '0,0,0,0') ('crop', crop),
    if (description != null && description.isNotEmpty) ('descr', description),
    if (id != null) ('id', id),
    if (place != null) ('place', place),
  ]) {
    drawing.attributes.add(_newAttrW(drawing, name, value));
  }
}

// Whether the attributes of a picture in a fragment are what [_setPicture]
// writes (the fragment may come from another program).
bool _isPicture(XmlElement drawing, Map<String, WoImageData> images) {
  final int? width = _int(_attrW(drawing, 'cx'));
  final int? height = _int(_attrW(drawing, 'cy'));
  final String? rotation = _attrW(drawing, 'rot');
  final String? crop = _attrW(drawing, 'crop');
  final String? place = _attrW(drawing, 'place');
  return images.containsKey(_attrW(drawing, 'image')) &&
      width != null && width > 0 && width <= _maxPictureEmu * 4 &&
      height != null && height > 0 && height <= _maxPictureEmu * 4 &&
      (rotation == null || _int(rotation) != null) &&
      (place == null || WoFloating._ofText(place) != null) &&
      (crop == null || RegExp(r'^-?\d{1,7},-?\d{1,7},-?\d{1,7},-?\d{1,7}$').hasMatch(crop));
}
