// Which pattern file serves which language.

/// The ids of the bundled pattern files (`data/hyph-<id>.woh`).
const List<String> woHyphenationPatternIds = <String>['de-1996', 'en-gb', 'en-us', 'fr'];

/// The id of the pattern file for [language], a language tag as in
/// `w:lang` (`de-DE`, `en-US`, `fr-CH`, …), or null if there is none.
///
/// German of all countries uses the reformed spelling (`de-1996`; Swiss
/// German writes ss for ß, which the patterns handle). English uses the
/// American patterns for `en-US` and `en` alone, the British ones for all
/// other countries.
String? woHyphenationPatternsFor(String language) {
  final List<String> parts = language.toLowerCase().replaceAll('_', '-').split('-');
  switch (parts.first) {
    case 'de':
      return 'de-1996';
    case 'en':
      return parts.length == 1 || parts[1] == 'us' ? 'en-us' : 'en-gb';
    case 'fr':
      return 'fr';
  }
  return null;
}
