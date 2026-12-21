// Reader for the metrics of TrueType and OpenType fonts.

part of '../wo_fonts.dart';

/// Thrown when a font file cannot be read.
class WoFontException implements Exception {
  /// Creates the exception with a [message].
  WoFontException(this.message);

  /// What is wrong with the font file.
  final String message;

  @override
  String toString() => 'WoFontException: $message';
}

/// The metrics of a TrueType or OpenType font file (`.ttf`, `.otf`).
///
/// Reads only what layout needs: the character map, advance widths, the
/// vertical metrics and pair kerning (the `kern` feature of `GPOS`, or the
/// old `kern` table). Glyph outlines are not read.
///
/// ```dart
/// final WoTrueTypeFont font = WoTrueTypeFont.parse(bytes);
/// final int glyph = font.glyphOf(0x41);          // 'A'
/// final int width = font.advanceOf(glyph);       // in font units
/// ```
///
/// Used by `tool/extract_metrics.dart` to build the bundled metric tables
/// ([WoFontMetrics]), and later to read the metrics of local fonts.
class WoTrueTypeFont {
  WoTrueTypeFont._(this._data, this._tables) {
    _readHead();
    _readHhea();
    _readOs2();
    _readPost();
    _readHmtx();
    _readCmap();
    _readNames();
  }

  /// Reads a font from the bytes of a `.ttf` or `.otf` file.
  ///
  /// Throws [WoFontException] if the file is not a font or a required table
  /// (`head`, `hhea`, `hmtx`, `cmap`) is missing.
  factory WoTrueTypeFont.parse(Uint8List bytes) {
    final ByteData data = ByteData.sublistView(bytes);
    if (bytes.length < 12) throw WoFontException('file too short');
    final int version = data.getUint32(0);
    if (version != 0x00010000 && version != 0x4F54544F && version != 0x74727565) {
      throw WoFontException('not a TrueType or OpenType font');
    }
    final int count = data.getUint16(4);
    final Map<String, ({int offset, int length})> tables =
        <String, ({int offset, int length})>{};
    for (int i = 0; i < count; i++) {
      final int record = 12 + 16 * i;
      if (record + 16 > bytes.length) throw WoFontException('table directory truncated');
      final String tag = String.fromCharCodes(bytes, record, record + 4);
      final int offset = data.getUint32(record + 8);
      final int length = data.getUint32(record + 12);
      if (offset + length > bytes.length) throw WoFontException('table $tag outside the file');
      tables[tag] = (offset: offset, length: length);
    }
    for (final String tag in const <String>['head', 'hhea', 'hmtx', 'cmap']) {
      if (!tables.containsKey(tag)) throw WoFontException('table $tag missing');
    }
    return WoTrueTypeFont._(data, tables);
  }

  final ByteData _data;
  final Map<String, ({int offset, int length})> _tables;

  // ---------------------------------------------------------------- names

  /// The family name (name id 16, or 1).
  String get familyName => _familyName;
  String _familyName = '';

  /// The style name (name id 17, or 2), e.g. "Bold Italic".
  String get styleName => _styleName;
  String _styleName = '';

  // ------------------------------------------------------- general metrics

  /// Font units per em, usually 1000 or 2048.
  int get unitsPerEm => _unitsPerEm;
  late final int _unitsPerEm;

  /// Whether the font is bold (`head.macStyle` bit 0 or `OS/2.fsSelection` bit 5).
  bool get isBold => _isBold;
  bool _isBold = false;

  /// Whether the font is italic (`head.macStyle` bit 1 or `OS/2.fsSelection` bit 0).
  bool get isItalic => _isItalic;
  bool _isItalic = false;

  /// Ascender of the `hhea` table (positive, above the baseline).
  int get hheaAscender => _hheaAscender;
  late final int _hheaAscender;

  /// Descender of the `hhea` table (negative, below the baseline).
  int get hheaDescender => _hheaDescender;
  late final int _hheaDescender;

  /// Line gap of the `hhea` table.
  int get hheaLineGap => _hheaLineGap;
  late final int _hheaLineGap;

  /// `OS/2.sTypoAscender` (positive); 0 without an `OS/2` table.
  int get typoAscender => _typoAscender;
  int _typoAscender = 0;

  /// `OS/2.sTypoDescender` (negative); 0 without an `OS/2` table.
  int get typoDescender => _typoDescender;
  int _typoDescender = 0;

  /// `OS/2.sTypoLineGap`; 0 without an `OS/2` table.
  int get typoLineGap => _typoLineGap;
  int _typoLineGap = 0;

  /// `OS/2.usWinAscent` (positive); the hhea ascender without an `OS/2` table.
  int get winAscent => _winAscent;
  late int _winAscent;

  /// `OS/2.usWinDescent` (positive, below the baseline); minus the hhea
  /// descender without an `OS/2` table.
  int get winDescent => _winDescent;
  late int _winDescent;

  /// `OS/2.sxHeight`; 0 if the table has no such field.
  int get xHeight => _xHeight;
  int _xHeight = 0;

  /// `OS/2.sCapHeight`; 0 if the table has no such field.
  int get capHeight => _capHeight;
  int _capHeight = 0;

  /// `OS/2.yStrikeoutPosition` (above the baseline).
  int get strikeoutPosition => _strikeoutPosition;
  int _strikeoutPosition = 0;

  /// `OS/2.yStrikeoutSize`.
  int get strikeoutSize => _strikeoutSize;
  int _strikeoutSize = 0;

  /// `post.underlinePosition` (negative, below the baseline).
  int get underlinePosition => _underlinePosition;
  int _underlinePosition = 0;

  /// `post.underlineThickness`.
  int get underlineThickness => _underlineThickness;
  int _underlineThickness = 0;

  // ------------------------------------------------- characters and glyphs

  /// Number of glyphs in the font.
  int get glyphCount => _advances.length;

  /// The glyph of [codePoint], or 0 (`.notdef`) if the font has none.
  int glyphOf(int codePoint) => _cmap[codePoint] ?? 0;

  /// All code points of the character map with their glyphs, sorted by code
  /// point.
  Map<int, int> get characterMap => _cmap;

  /// The advance width of [glyph] in font units.
  int advanceOf(int glyph) {
    if (glyph < 0 || glyph >= _advances.length) return _advances.isEmpty ? 0 : _advances[0];
    return _advances[glyph];
  }

  late final List<int> _advances;
  late final Map<int, int> _cmap;

  // ---------------------------------------------------------------- reading

  ByteData _table(String tag) {
    final ({int offset, int length})? t = _tables[tag];
    if (t == null) throw WoFontException('table $tag missing');
    return ByteData.sublistView(_data, t.offset, t.offset + t.length);
  }

  bool _has(String tag) => _tables.containsKey(tag);

  void _readHead() {
    final ByteData head = _table('head');
    _unitsPerEm = head.getUint16(18);
    if (_unitsPerEm < 16) throw WoFontException('invalid unitsPerEm $_unitsPerEm');
    final int macStyle = head.getUint16(44);
    _isBold = macStyle & 1 != 0;
    _isItalic = macStyle & 2 != 0;
  }

  late final int _numberOfHMetrics;

  void _readHhea() {
    final ByteData hhea = _table('hhea');
    _hheaAscender = hhea.getInt16(4);
    _hheaDescender = hhea.getInt16(6);
    _hheaLineGap = hhea.getInt16(8);
    _numberOfHMetrics = hhea.getUint16(34);
    _winAscent = _hheaAscender;
    _winDescent = -_hheaDescender;
  }

  void _readOs2() {
    if (!_has('OS/2')) return;
    final ByteData os2 = _table('OS/2');
    final int version = os2.getUint16(0);
    _strikeoutSize = os2.getInt16(26);
    _strikeoutPosition = os2.getInt16(28);
    final int fsSelection = os2.getUint16(62);
    if (fsSelection & 0x20 != 0) _isBold = true;
    if (fsSelection & 0x01 != 0) _isItalic = true;
    _typoAscender = os2.getInt16(68);
    _typoDescender = os2.getInt16(70);
    _typoLineGap = os2.getInt16(72);
    _winAscent = os2.getUint16(74);
    _winDescent = os2.getUint16(76);
    if (version >= 2 && os2.lengthInBytes >= 90) {
      _xHeight = os2.getInt16(86);
      _capHeight = os2.getInt16(88);
    }
  }

  void _readPost() {
    if (!_has('post')) return;
    final ByteData post = _table('post');
    _underlinePosition = post.getInt16(8);
    _underlineThickness = post.getInt16(10);
  }

  void _readHmtx() {
    final ByteData hmtx = _table('hmtx');
    int glyphs = _numberOfHMetrics;
    if (_has('maxp')) glyphs = _table('maxp').getUint16(4);
    if (_numberOfHMetrics == 0 || hmtx.lengthInBytes < 4 * _numberOfHMetrics) {
      throw WoFontException('invalid hmtx table');
    }
    final List<int> advances = List<int>.filled(glyphs < _numberOfHMetrics ? _numberOfHMetrics : glyphs, 0);
    for (int i = 0; i < _numberOfHMetrics; i++) {
      advances[i] = hmtx.getUint16(4 * i);
    }
    // Glyphs after numberOfHMetrics repeat the last advance.
    for (int i = _numberOfHMetrics; i < advances.length; i++) {
      advances[i] = advances[_numberOfHMetrics - 1];
    }
    _advances = advances;
  }

  void _readCmap() {
    final ByteData cmap = _table('cmap');
    final int count = cmap.getUint16(2);
    // Prefer a full Unicode table (format 12), then the BMP (format 4).
    int? best;
    int bestRank = -1;
    for (int i = 0; i < count; i++) {
      final int platform = cmap.getUint16(4 + 8 * i);
      final int encoding = cmap.getUint16(6 + 8 * i);
      final int offset = cmap.getUint32(8 + 8 * i);
      if (offset + 2 > cmap.lengthInBytes) continue;
      final int format = cmap.getUint16(offset);
      final bool unicode = platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10));
      if (!unicode) continue;
      final int rank = format == 12 ? 2 : (format == 4 ? 1 : -1);
      if (rank > bestRank) {
        best = offset;
        bestRank = rank;
      }
    }
    if (best == null) throw WoFontException('no Unicode character map');
    final Map<int, int> map = <int, int>{};
    if (bestRank == 2) {
      final int groups = cmap.getUint32(best + 12);
      for (int g = 0; g < groups; g++) {
        final int p = best + 16 + 12 * g;
        final int start = cmap.getUint32(p);
        final int end = cmap.getUint32(p + 4);
        final int glyph = cmap.getUint32(p + 8);
        for (int c = start; c <= end; c++) {
          final int gid = glyph + c - start;
          if (gid != 0) map[c] = gid;
        }
      }
    } else {
      final int segX2 = cmap.getUint16(best + 6);
      final int ends = best + 14;
      final int starts = ends + segX2 + 2;
      final int deltas = starts + segX2;
      final int rangeOffsets = deltas + segX2;
      for (int s = 0; s < segX2 ~/ 2; s++) {
        final int end = cmap.getUint16(ends + 2 * s);
        final int start = cmap.getUint16(starts + 2 * s);
        final int delta = cmap.getInt16(deltas + 2 * s);
        final int rangeOffset = cmap.getUint16(rangeOffsets + 2 * s);
        for (int c = start; c <= end && c != 0xFFFF; c++) {
          int gid;
          if (rangeOffset == 0) {
            gid = (c + delta) & 0xFFFF;
          } else {
            final int p = rangeOffsets + 2 * s + rangeOffset + 2 * (c - start);
            if (p + 2 > cmap.lengthInBytes) continue;
            gid = cmap.getUint16(p);
            if (gid != 0) gid = (gid + delta) & 0xFFFF;
          }
          if (gid != 0) map[c] = gid;
        }
      }
    }
    final List<int> keys = map.keys.toList()..sort();
    _cmap = <int, int>{for (final int k in keys) k: map[k]!};
  }

  void _readNames() {
    if (!_has('name')) return;
    final ByteData name = _table('name');
    final int count = name.getUint16(2);
    final int strings = name.getUint16(4);
    final Map<int, String> found = <int, String>{};
    for (int i = 0; i < count; i++) {
      final int r = 6 + 12 * i;
      final int platform = name.getUint16(r);
      final int encoding = name.getUint16(r + 2);
      final int language = name.getUint16(r + 4);
      final int id = name.getUint16(r + 6);
      final int length = name.getUint16(r + 8);
      final int offset = strings + name.getUint16(r + 10);
      if (id != 1 && id != 2 && id != 16 && id != 17) continue;
      if (offset + length > name.lengthInBytes) continue;
      // Windows, Unicode BMP, US English.
      if (platform != 3 || encoding != 1 || language != 0x409) continue;
      final List<int> units = <int>[
        for (int k = 0; k < length - 1; k += 2) name.getUint16(offset + k),
      ];
      found[id] = String.fromCharCodes(units);
    }
    _familyName = found[16] ?? found[1] ?? '';
    _styleName = found[17] ?? found[2] ?? '';
  }

  // ---------------------------------------------------------------- kerning

  /// The pair kerning of the `kern` feature of `GPOS` (or of the old `kern`
  /// table if the font has no `GPOS`), in font units, as a map from the
  /// glyph pair to the change of the first glyph's advance. Only pairs with
  /// a value other than 0 and glyphs in [glyphs] are returned.
  ///
  /// Within one lookup the first subtable that covers a pair wins; the
  /// values of several lookups are added.
  Map<(int, int), int> kerningPairs(Set<int> glyphs) {
    final Map<(int, int), int> result = <(int, int), int>{};
    if (_has('GPOS')) {
      _gposKerning(glyphs, result);
    } else if (_has('kern')) {
      _kernTable(glyphs, result);
    }
    result.removeWhere(((int, int) key, int value) => value == 0);
    return result;
  }

  void _kernTable(Set<int> glyphs, Map<(int, int), int> result) {
    final ByteData kern = _table('kern');
    final int count = kern.getUint16(2);
    int p = 4;
    for (int t = 0; t < count && p + 6 <= kern.lengthInBytes; t++) {
      final int length = kern.getUint16(p + 2);
      final int coverage = kern.getUint16(p + 4);
      final int format = coverage >> 8;
      final bool horizontal = coverage & 1 != 0;
      if (format == 0 && horizontal) {
        final int pairs = kern.getUint16(p + 6);
        for (int i = 0; i < pairs; i++) {
          final int q = p + 14 + 6 * i;
          final int left = kern.getUint16(q);
          final int right = kern.getUint16(q + 2);
          if (!glyphs.contains(left) || !glyphs.contains(right)) continue;
          final (int, int) key = (left, right);
          result[key] = (result[key] ?? 0) + kern.getInt16(q + 4);
        }
      }
      p += length;
    }
  }

  void _gposKerning(Set<int> glyphs, Map<(int, int), int> result) {
    final ByteData gpos = _table('GPOS');
    final int featureList = gpos.getUint16(6);
    final int lookupList = gpos.getUint16(8);
    // Lookups of all 'kern' features, in lookup order.
    final Set<int> lookups = <int>{};
    final int features = gpos.getUint16(featureList);
    for (int i = 0; i < features; i++) {
      final int r = featureList + 2 + 6 * i;
      final String tag = String.fromCharCodes(<int>[
        gpos.getUint8(r), gpos.getUint8(r + 1), gpos.getUint8(r + 2), gpos.getUint8(r + 3),
      ]);
      if (tag != 'kern') continue;
      final int feature = featureList + gpos.getUint16(r + 4);
      final int indices = gpos.getUint16(feature + 2);
      for (int k = 0; k < indices; k++) {
        lookups.add(gpos.getUint16(feature + 4 + 2 * k));
      }
    }
    final List<int> glyphList = glyphs.toList()..sort();
    for (final int index in lookups.toList()..sort()) {
      final int lookup = lookupList + gpos.getUint16(lookupList + 2 + 2 * index);
      final int type = gpos.getUint16(lookup);
      final int subtables = gpos.getUint16(lookup + 4);
      final Map<(int, int), int> inLookup = <(int, int), int>{};
      for (int s = 0; s < subtables; s++) {
        int subtable = lookup + gpos.getUint16(lookup + 6 + 2 * s);
        if (type == 9) {
          // Extension positioning: the real type and a 32 bit offset.
          final int extensionType = gpos.getUint16(subtable + 2);
          subtable += gpos.getUint32(subtable + 4);
          if (extensionType != 2) continue;
        } else if (type != 2) {
          continue;
        }
        _pairPositioning(gpos, subtable, glyphs, glyphList, inLookup);
      }
      inLookup.forEach(((int, int) key, int value) {
        result[key] = (result[key] ?? 0) + value;
      });
    }
  }

  // Reads one pair positioning subtable; pairs already in [into] are kept
  // (the first subtable that covers a pair wins).
  void _pairPositioning(ByteData gpos, int subtable, Set<int> glyphs,
      List<int> glyphList, Map<(int, int), int> into) {
    final int format = gpos.getUint16(subtable);
    final List<int> coverage = _coverage(gpos, subtable + gpos.getUint16(subtable + 2));
    final int valueFormat1 = gpos.getUint16(subtable + 4);
    final int valueFormat2 = gpos.getUint16(subtable + 6);
    final int size1 = _valueRecordSize(valueFormat1);
    final int size2 = _valueRecordSize(valueFormat2);
    if (format == 1) {
      final int setCount = gpos.getUint16(subtable + 8);
      for (int i = 0; i < setCount && i < coverage.length; i++) {
        final int first = coverage[i];
        if (!glyphs.contains(first)) continue;
        final int set = subtable + gpos.getUint16(subtable + 10 + 2 * i);
        final int pairs = gpos.getUint16(set);
        for (int k = 0; k < pairs; k++) {
          final int r = set + 2 + k * (2 + size1 + size2);
          final int second = gpos.getUint16(r);
          if (!glyphs.contains(second)) continue;
          into.putIfAbsent((first, second), () => _xAdvance(gpos, r + 2, valueFormat1));
        }
      }
    } else if (format == 2) {
      final Map<int, int> class1 = _classDef(gpos, subtable + gpos.getUint16(subtable + 8));
      final Map<int, int> class2 = _classDef(gpos, subtable + gpos.getUint16(subtable + 10));
      final int class1Count = gpos.getUint16(subtable + 12);
      final int class2Count = gpos.getUint16(subtable + 14);
      final int recordSize = size1 + size2;
      for (final int first in coverage) {
        if (!glyphs.contains(first)) continue;
        final int c1 = class1[first] ?? 0;
        if (c1 >= class1Count) continue;
        for (final int second in glyphList) {
          final int c2 = class2[second] ?? 0;
          if (c2 >= class2Count) continue;
          final int r = subtable + 16 + (c1 * class2Count + c2) * recordSize;
          into.putIfAbsent((first, second), () => _xAdvance(gpos, r, valueFormat1));
        }
      }
    }
  }

  static int _valueRecordSize(int format) {
    int size = 0;
    for (int bit = 0; bit < 8; bit++) {
      if (format & (1 << bit) != 0) size += 2;
    }
    return size;
  }

  // The XAdvance of a value record (bit 2 of the format), or 0.
  static int _xAdvance(ByteData data, int record, int format) {
    if (format & 0x4 == 0) return 0;
    int p = record;
    if (format & 0x1 != 0) p += 2;
    if (format & 0x2 != 0) p += 2;
    return data.getInt16(p);
  }

  static List<int> _coverage(ByteData data, int offset) {
    final int format = data.getUint16(offset);
    final int count = data.getUint16(offset + 2);
    final List<int> glyphs = <int>[];
    if (format == 1) {
      for (int i = 0; i < count; i++) {
        glyphs.add(data.getUint16(offset + 4 + 2 * i));
      }
    } else if (format == 2) {
      for (int i = 0; i < count; i++) {
        final int r = offset + 4 + 6 * i;
        final int start = data.getUint16(r);
        final int end = data.getUint16(r + 2);
        for (int g = start; g <= end; g++) {
          glyphs.add(g);
        }
      }
    }
    return glyphs;
  }

  static Map<int, int> _classDef(ByteData data, int offset) {
    final Map<int, int> classes = <int, int>{};
    final int format = data.getUint16(offset);
    if (format == 1) {
      final int start = data.getUint16(offset + 2);
      final int count = data.getUint16(offset + 4);
      for (int i = 0; i < count; i++) {
        final int c = data.getUint16(offset + 6 + 2 * i);
        if (c != 0) classes[start + i] = c;
      }
    } else if (format == 2) {
      final int count = data.getUint16(offset + 2);
      for (int i = 0; i < count; i++) {
        final int r = offset + 4 + 6 * i;
        final int start = data.getUint16(r);
        final int end = data.getUint16(r + 2);
        final int c = data.getUint16(r + 4);
        if (c == 0) continue;
        for (int g = start; g <= end; g++) {
          classes[g] = c;
        }
      }
    }
    return classes;
  }
}
