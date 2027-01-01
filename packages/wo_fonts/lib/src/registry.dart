// The bundled metric tables.

part of '../wo_fonts.dart';

/// The key of a metric table: the family in lower case and the style,
/// e.g. `carlito|bi`.
String woMetricKey(String family, {bool bold = false, bool italic = false}) =>
    '${family.toLowerCase()}|${bold ? 'b' : ''}${italic ? 'i' : ''}';

final Map<String, WoFontMetrics> _woDecodedMetrics = <String, WoFontMetrics>{};

// The underlines of the Microsoft fonts that the bundled fonts stand for
// (Arial, Times New Roman, Courier New, Calibri, Cambria), in font units: Word
// draws them exactly so, from the position downwards. The substitutes say
// something else; Liberation has the line higher by its thickness, in the
// letters.
const Map<String, ({int position, int thickness})> _woUnderlines = <String, ({int position, int thickness})>{
  'liberation sans': (position: -217, thickness: 150),
  'liberation serif': (position: -223, thickness: 100),
  'liberation mono': (position: -477, thickness: 84),
  'carlito': (position: -232, thickness: 134),
  'caladea': (position: -61, thickness: 57), // -125, 116 of 2048
};
const Map<String, ({int position, int thickness})> _woBoldUnderlines = <String, ({int position, int thickness})>{
  'liberation sans': (position: -217, thickness: 215),
  'liberation serif': (position: -223, thickness: 195),
  'liberation mono': (position: -477, thickness: 205),
  'carlito': (position: -232, thickness: 134),
  'caladea': (position: -51, thickness: 76), // -105, 156 of 2048
};

/// The families with bundled metric tables (Liberation Sans, Serif and
/// Mono, Carlito, Caladea), in lower case.
List<String> get woMetricFamilies => <String>{
      for (final String key in _woMetricTables.keys) key.substring(0, key.indexOf('|')),
    }.toList();

/// The bundled metrics of [family] in the given style, or null if there
/// are none.
///
/// [family] may also be a Microsoft font with a metric compatible
/// substitute ([woMetricCompatibleFont]): `Calibri` gives the metrics of
/// Carlito. Tables are decoded on first use and then kept.
///
/// ```dart
/// final WoFontMetrics? times = woFontMetrics('Times New Roman', bold: true);
/// ```
WoFontMetrics? woFontMetrics(String family, {bool bold = false, bool italic = false}) {
  final String name = woMetricCompatibleFont(family) ?? family;
  final String key = woMetricKey(name, bold: bold, italic: italic);
  final WoFontMetrics? decoded = _woDecodedMetrics[key];
  if (decoded != null) return decoded;
  final String? table = _woMetricTables[key];
  if (table == null) return null;
  final WoFontMetrics metrics = WoFontMetrics.decode(base64.decode(table),
      underline: (bold ? _woBoldUnderlines : _woUnderlines)[name.toLowerCase()]);
  _woDecodedMetrics[key] = metrics;
  return metrics;
}

/// The metrics of DejaVu Sans for the characters that none of the fonts of
/// [woMetricFamilies] has: symbols (⇒ ∈ ₽ ☐ ✓), Georgian, Armenian, … It has
/// no letters of other scripts ([WoFontMetrics.hasCharacter] is false for
/// them), so [woFontMetrics] does not know the family; and no italic style.
///
/// Right to left scripts are left out, as they are not shaped yet. Chinese,
/// Japanese and Korean are in no bundled font.
WoFontMetrics woFallbackMetrics({bool bold = false}) => _woDecodedMetrics.putIfAbsent(
    'fallback|${bold ? 'b' : ''}', () => WoFontMetrics.decode(base64.decode(_woFallbackTables[bold ? 'b' : '']!)));
