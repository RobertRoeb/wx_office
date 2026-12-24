// Choice of the metrics a character is measured with.

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';

/// The metrics to measure [codePoint] with in [format]: the font of ASCII
/// characters ([WoRunFormat.font]) below U+0080, else [WoRunFormat.fontOther],
/// in the style of the run.
///
/// Fonts without bundled metrics (e.g. Aptos, the default of recent Word
/// versions) are measured with a free font of the same kind, chosen by the
/// font table's `w:family`: `roman` → Liberation Serif, `modern` →
/// Liberation Mono, anything else → Liberation Sans. Calibri Light (the
/// headings of Word 2013 to 2021) is measured with Carlito: the same heights,
/// and widths that differ by about 1 %. The viewer has to draw
/// with the same font so that the text fits the computed positions.
///
/// A character that this font lacks is measured (and drawn) with another
/// bundled font that has it: Caladea has neither Greek nor Cyrillic letters,
/// which Cambria has, so they come from Liberation Serif. They are about a
/// tenth narrower than in Cambria. The height of the line stays that of the
/// font itself, see [woLayoutLineMetrics].
WoFontMetrics woLayoutMetrics(WoRunFormat format, int codePoint) {
  final WoFontMetrics metrics = _metricsOf(codePoint < 0x80 ? format.font : format.fontOther, format);
  if (codePoint < 0x80 || _has(metrics, codePoint)) return metrics;
  final List<String> others = _others[metrics.family.toLowerCase()] ?? const <String>[];
  WoFontMetrics? first;
  for (final String family in others) {
    final WoFontMetrics other = woFontMetrics(family, bold: format.bold, italic: format.italic)!;
    if (_has(other, codePoint)) return other;
    first ??= other;
  }
  // No bundled font has it, the viewer draws it with a font of the system:
  // the boxes that Caladea and Carlito have for missing characters are too
  // narrow (0.22 and 0.5 em), those of the Liberation fonts are not.
  return metrics.family == 'Caladea' || metrics.family == 'Carlito' ? first ?? metrics : metrics;
}

/// The metrics that give text in [format], measured with [metrics], its
/// height on the line: [metrics], or those of the font of the run if
/// [metrics] stand in for characters it lacks. The Microsoft font has them
/// (Cambria has Greek letters), so they do not make a line higher in Word.
WoFontMetrics woLayoutLineMetrics(WoRunFormat format, WoFontMetrics metrics) {
  if (identical(metrics, _metricsOf(format.font, format))) return metrics;
  return _metricsOf(format.fontOther, format);
}

WoFontMetrics _metricsOf(String font, WoRunFormat format) =>
    woFontMetrics(_near[font.toLowerCase()] ?? font, bold: format.bold, italic: format.italic) ??
    woFontMetrics(woLayoutFallbackFont(format.fontKind), bold: format.bold, italic: format.italic)!;

// Whether the font draws the character, if only as a normal space or hyphen.
bool _has(WoFontMetrics metrics, int codePoint) => metrics.hasCharacter(metrics.shownAs(codePoint));

// Where to look for characters that a font lacks: similar fonts first.
const Map<String, List<String>> _others = <String, List<String>>{
  'caladea': <String>['Liberation Serif', 'Carlito', 'Liberation Sans'],
  'carlito': <String>['Liberation Sans', 'Liberation Serif'],
  'liberation serif': <String>['Liberation Sans', 'Carlito', 'Caladea'],
  'liberation sans': <String>['Carlito', 'Liberation Serif', 'Caladea'],
  'liberation mono': <String>['Liberation Sans', 'Carlito', 'Liberation Serif', 'Caladea'],
};

// Fonts that a bundled one is near to, without being metric compatible.
const Map<String, String> _near = <String, String>{'calibri light': 'Carlito'};

/// The bundled font used for a font without metrics of the generic [kind]
/// (`roman`, `swiss`, `modern`, … from the font table, or null).
String woLayoutFallbackFont(String? kind) => switch (kind) {
      'roman' => 'Liberation Serif',
      'modern' => 'Liberation Mono',
      _ => 'Liberation Sans',
    };
