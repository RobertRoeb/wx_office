// The bundled metric tables.

part of '../wo_fonts.dart';

/// The key of a metric table: the family in lower case and the style,
/// e.g. `carlito|bi`.
String woMetricKey(String family, {bool bold = false, bool italic = false}) =>
    '${family.toLowerCase()}|${bold ? 'b' : ''}${italic ? 'i' : ''}';

final Map<String, WoFontMetrics> _woDecodedMetrics = <String, WoFontMetrics>{};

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
  final WoFontMetrics metrics = WoFontMetrics.decode(base64.decode(table));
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
