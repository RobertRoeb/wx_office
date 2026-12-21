// Units of the layout engine.

/// Twips per inch.
const int woTwipsPerInch = 1440;

/// Twips per typographic point.
const int woTwipsPerPoint = 20;

/// Converts centimetres to twips, rounded to the nearest twip.
int woCmToTwips(double cm) => (cm * woTwipsPerInch / 2.54).round();

/// Converts twips to centimetres.
double woTwipsToCm(int twips) => twips * 2.54 / woTwipsPerInch;

/// Converts points to twips, rounded to the nearest twip.
int woPointsToTwips(double points) => (points * woTwipsPerPoint).round();

/// Converts twips to device pixels at [dpi] pixels per inch.
///
/// This is the only place where layout results leave integer twips; call it
/// when drawing, never during layout.
double woTwipsToPixels(int twips, double dpi) => twips * dpi / woTwipsPerInch;
