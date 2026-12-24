// Choice of the metrics a character is measured with.

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';

/// The metrics to measure [codePoint] with in [format]: the font of ASCII
/// characters ([WoRunFormat.font]) below U+0080, else [WoRunFormat.fontOther],
/// in the style of the run.
///
/// Fonts without bundled metrics (e.g. Aptos, the default of recent Word
/// versions, but see [woLayoutFontHeight]) are measured with a free font of the same kind, chosen by the
/// font table's `w:family`: `roman` → Liberation Serif, `modern` →
/// Liberation Mono, anything else → Liberation Sans. Calibri Light (the
/// headings of Word 2013 to 2021) is measured with Carlito: the same heights,
/// and widths that differ by about 1 %. The viewer has to draw
/// with the same font so that the text fits the computed positions.
///
/// A character that this font lacks is measured (and drawn) with another
/// bundled font that has it: Caladea has neither Greek nor Cyrillic letters,
/// which Cambria has, so they come from Liberation Serif. They are about a
/// tenth narrower than in Cambria. Symbols that none of them has come from
/// DejaVu Sans ([woFallbackMetrics]). The height of the line does not depend on
/// these, see [woLayoutLineMetrics] and [woLayoutSymbolHeight].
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
  final WoFontMetrics symbols = woFallbackMetrics(bold: format.bold);
  if (_has(symbols, codePoint)) return symbols;
  // No bundled font has it, the viewer draws it with a font of the system:
  // the boxes that Caladea and Carlito have for missing characters are too
  // narrow (0.22 and 0.5 em), those of the Liberation fonts are not.
  return metrics.family == 'Caladea' || metrics.family == 'Carlito' ? first ?? metrics : metrics;
}

/// The metrics to measure a letter with its combining accents with
/// ([cluster], e.g. `x` + U+0301): like [woLayoutMetrics], but the font needs
/// all of it, as one character or as letter and accents, so that the accents
/// fit their letter. Carlito and Caladea have no combining accents, only
/// the usual letters with an accent.
WoFontMetrics woLayoutClusterMetrics(WoRunFormat format, String cluster) {
  final int letter = cluster.runes.first;
  bool hasAll(WoFontMetrics m) => m.composed(cluster).runes.every((int c) => _has(m, c));
  final WoFontMetrics metrics = _metricsOf(letter < 0x80 ? format.font : format.fontOther, format);
  if (hasAll(metrics)) return metrics;
  for (final String family in _others[metrics.family.toLowerCase()] ?? const <String>[]) {
    final WoFontMetrics other = woFontMetrics(family, bold: format.bold, italic: format.italic)!;
    if (hasAll(other)) return other;
  }
  final WoFontMetrics symbols = woFallbackMetrics(bold: format.bold);
  if (hasAll(symbols)) return symbols;
  return woLayoutMetrics(format, letter);
}

/// The metrics that give [text] in [format], measured with [metrics], its
/// height on the line: [metrics], or those of the font of the run if
/// [metrics] stand in for characters it lacks. The Microsoft font has them
/// (Cambria has Greek letters), so they do not make a line higher in Word;
/// for symbols it lacks as well see [woLayoutSymbolHeight].
WoFontMetrics woLayoutLineMetrics(WoRunFormat format, WoFontMetrics metrics, [String text = '']) {
  final WoFontMetrics ascii = _metricsOf(format.font, format);
  if (identical(metrics, ascii)) return metrics;
  return text.isNotEmpty && text.codeUnitAt(0) < 0x80 ? ascii : _metricsOf(format.fontOther, format);
}

/// The ascent and descent of a font in units of 1/2048 of its size.
typedef WoFontHeight = ({int ascent, int descent});

/// The height on the line of a font that is measured and drawn with another
/// one ([woLayoutMetrics]), or null if that one gives the height.
///
/// Known for Aptos, the default font of Word since 2023, with its sans serif
/// variants, which are all of the same height, and for the fonts of bullets:
/// Symbol is higher than most text fonts, so its bullets make a line a little
/// higher. These are not free fonts; the heights were measured in PDFs that
/// Word wrote (Aptos with 100 pt: a line of 122.1 pt, the baseline 94 pt
/// below its top). The widths are those of the font that stands in.
WoFontHeight? woLayoutFontHeight(String font) => _heights[font.toLowerCase()];

const WoFontHeight _aptos = (ascent: 1925, descent: 575);
const Map<String, WoFontHeight> _heights = <String, WoFontHeight>{
  'aptos': _aptos,
  'aptos display': _aptos,
  'aptos narrow': _aptos,
  'aptos light': _aptos,
  'aptos semibold': _aptos,
  'aptos extrabold': _aptos,
  'aptos black': _aptos,
  'symbol': (ascent: 2058, descent: 450),
  'wingdings': (ascent: 1836, descent: 436),
  'wingdings 2': (ascent: 1724, descent: 435),
  'wingdings 3': (ascent: 1896, descent: 435),
  'webdings': (ascent: 1640, descent: 408),
};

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
