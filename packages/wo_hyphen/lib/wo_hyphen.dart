/// Hyphenation of wxoffice with Liang's algorithm and the patterns of
/// hyph-utf8 (TeX).
///
/// The patterns of a language are in a text file of their own
/// (`data/hyph-<id>.woh`, made by `tool/build_patterns.dart`), so that the
/// web version loads only the languages a document needs. The application
/// loads the file and passes its text to [WoHyphenator.parse]:
///
/// ```dart
/// final String? id = woHyphenationPatternsFor('de-DE');      // 'de-1996'
/// final WoHyphenator german = WoHyphenator.parse(text);       // hyph-de-1996.woh
/// german.positions('Silbentrennung');                         // [3, 5, 9]
/// german.hyphenate('Silbentrennung');                         // 'Sil-ben-tren-nung'
/// ```
///
/// Everything is plain Dart without platform code, so a word is hyphenated
/// the same way on every platform.
library;

export 'src/hyphenator.dart';
export 'src/languages.dart';
