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
WoFontMetrics woLayoutMetrics(WoRunFormat format, int codePoint) {
  final String font = codePoint < 0x80 ? format.font : format.fontOther;
  return woFontMetrics(_near[font.toLowerCase()] ?? font, bold: format.bold, italic: format.italic) ??
      woFontMetrics(woLayoutFallbackFont(format.fontKind), bold: format.bold, italic: format.italic)!;
}

// Fonts that a bundled one is near to, without being metric compatible.
const Map<String, String> _near = <String, String>{'calibri light': 'Carlito'};

/// The bundled font used for a font without metrics of the generic [kind]
/// (`roman`, `swiss`, `modern`, … from the font table, or null).
String woLayoutFallbackFont(String? kind) => switch (kind) {
      'roman' => 'Liberation Serif',
      'modern' => 'Liberation Mono',
      _ => 'Liberation Sans',
    };
