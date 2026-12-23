// Finding text, and what replaces it.

part of '../../wo_docx.dart';

/// A place where a text was found: from [start] to [end] in the
/// [WoParagraph.text] of [paragraph].
typedef WoTextMatch = ({WoParagraph paragraph, int start, int end});

/// What to look for, by the rules of Word (measured there):
///
/// * Upper and lower case are the same unless [matchCase]; accents and umlauts
///   are not (`a` does not find `ä`, nor `ss` `ß`).
/// * A space finds a non-breaking space too, a hyphen a non-breaking hyphen,
///   a straight quotation mark or apostrophe a curly one, but not the other
///   way round. Soft hyphens in the text are skipped.
/// * [wholeWords]: no letter or digit before and after it; `_`, `-` and `'`
///   end a word.
/// * Matches do not overlap, and do not go from one paragraph to the next.
///
/// Two rules are simpler than in Word: a straight quotation mark finds all
/// curly ones (Word leaves some out, depending on the language), and hyphens
/// are the same whether they are characters or elements of the file.
///
/// ```dart
/// final WoSearch search = WoSearch('hello');
/// for (final WoTextMatch match in document.find(search)) { … }
/// ```
class WoSearch {
  /// Creates a search for [text].
  WoSearch(this.text, {this.matchCase = false, this.wholeWords = false})
      : _spaces = text.contains(' '),
        _hyphens = text.contains('-'),
        _quotes = text.contains('"') || text.contains("'") {
    _needle = _fold(text.replaceAll('\u00AD', ''));
  }

  /// The text to look for; an empty one finds nothing.
  final String text;

  /// Whether upper and lower case must be the same.
  final bool matchCase;

  /// Whether only whole words are found.
  final bool wholeWords;

  final bool _spaces;
  final bool _hyphens;
  final bool _quotes;
  late final String _needle;

  static final RegExp _allSpaces = RegExp('[\u00A0\u2007\u202F]');
  static final RegExp _doubleQuotes = RegExp('[\u201C-\u201F]');
  static final RegExp _singleQuotes = RegExp('[\u2018-\u201B]');
  static final RegExp _wordCharacter = RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true);

  // [s] with what counts as the same made the same, of the same length.
  String _fold(String s) {
    String result = s;
    if (_spaces) result = result.replaceAll(_allSpaces, ' ');
    if (_hyphens) result = result.replaceAll('\u2011', '-');
    if (_quotes) result = result.replaceAll(_doubleQuotes, '"').replaceAll(_singleQuotes, "'");
    if (matchCase) return result;
    final String lower = result.toLowerCase();
    if (lower.length == result.length) return lower;
    // (a few letters get longer: they stay)
    return result.split('').map((String c) => c.toLowerCase().length == 1 ? c.toLowerCase() : c).join();
  }

  /// The places of the text in [text], in order.
  List<({int start, int end})> matchesIn(String text) {
    final List<({int start, int end})> result = <({int start, int end})>[];
    if (_needle.isEmpty) return result;
    // without soft hyphens; then [at] has the places of the characters
    String searched = text;
    List<int>? at;
    if (text.contains('\u00AD')) {
      at = <int>[
        for (int i = 0; i < text.length; i++)
          if (text.codeUnitAt(i) != 0xAD) i,
      ];
      searched = text.replaceAll('\u00AD', '');
    }
    final String folded = _fold(searched);
    int from = 0;
    while (true) {
      final int start = folded.indexOf(_needle, from);
      if (start < 0) return result;
      final int end = start + _needle.length;
      if (wholeWords && (_isWordAt(searched, start, before: true) || _isWordAt(searched, end, before: false))) {
        from = start + 1;
        continue;
      }
      result.add((start: at?[start] ?? start, end: at == null ? end : at[end - 1] + 1));
      from = end;
    }
  }

  // Whether the character before or after the place [i] belongs to a word.
  static bool _isWordAt(String text, int i, {required bool before}) {
    if (before ? i == 0 : i == text.length) return false;
    int start = before ? i - 1 : i;
    int end = start + 1;
    if (before && start > 0 && text.codeUnitAt(start) & 0xFC00 == 0xDC00) start--;
    if (!before && end < text.length && text.codeUnitAt(start) & 0xFC00 == 0xD800) end++;
    return _wordCharacter.hasMatch(text.substring(start, end));
  }

  /// What replaces the text [found]: [replacement] in capitals if [found]
  /// is in capitals, with a capital if it begins with one, else unchanged, as
  /// in Word. With [matchCase] always unchanged.
  String replacementFor(String found, String replacement) {
    if (matchCase || replacement.isEmpty) return replacement;
    final String upper = found.toUpperCase();
    if (found == found.toLowerCase()) return replacement;
    if (found == upper) return replacement.toUpperCase();
    final String first = String.fromCharCode(found.runes.first);
    if (first == first.toLowerCase()) return replacement;
    final String letter = String.fromCharCode(replacement.runes.first);
    return letter.toUpperCase() + replacement.substring(letter.length);
  }
}

/// Finding and replacing text in a document.
extension WoFinding on WoDocument {
  /// The places where [search] finds text in [paragraphs], by default those of
  /// the body with its tables, in reading order. Hidden text is not
  /// found, nor text with hidden text inside, as in Word.
  List<WoTextMatch> find(WoSearch search, {Iterable<WoParagraph>? paragraphs}) {
    final List<WoTextMatch> result = <WoTextMatch>[];
    for (final WoParagraph paragraph in paragraphs ?? this.paragraphs) {
      final List<({int start, int end})> matches = search.matchesIn(paragraph.text);
      if (matches.isEmpty) continue;
      final List<({int start, int end})> hidden = _hiddenIn(paragraph);
      for (final ({int start, int end}) m in matches) {
        if (hidden.any((({int start, int end}) h) => h.start < m.end && m.start < h.end)) continue;
        result.add((paragraph: paragraph, start: m.start, end: m.end));
      }
    }
    return result;
  }

  // The hidden text of [paragraph].
  List<({int start, int end})> _hiddenIn(WoParagraph paragraph) {
    final List<({int start, int end})> result = <({int start, int end})>[];
    int at = 0;
    for (final WoRun run in paragraph.runs) {
      final int end = at + run.text.length;
      if (end > at && formats.runFormat(paragraph, run).hidden) result.add((start: at, end: end));
      at = end;
    }
    return result;
  }
}

/// Replacing text that was found.
extension WoReplacing on WoHistory {
  /// Replaces the text of [match], found by [search], with [replacement] in the
  /// open transaction (see [transact]). The new text has the formatting of
  /// the first character it replaces, and its capitals
  /// ([WoSearch.replacementFor]). Returns the place behind it.
  ///
  /// The paragraph is a new one afterwards: of several matches in a
  /// paragraph the last one has to be replaced first, and the others in the
  /// paragraph that is returned.
  WoTextPoint replaceMatch(WoSearch search, WoTextMatch match, String replacement) {
    final String found = match.paragraph.text.substring(match.start, match.end);
    final String text = search.replacementFor(found, replacement);
    if (text.isEmpty) {
      return apply(WoDeleteText(
          (paragraph: match.paragraph, offset: match.start), (paragraph: match.paragraph, offset: match.end))).caret;
    }
    // behind the first character, so that it gets the formatting of that
    final int first = match.start + String.fromCharCode(found.runes.first).length;
    WoParagraph p = apply(WoInsertText(match.paragraph, first, text)).caret.paragraph;
    if (match.end > first) {
      p = apply(WoDeleteText(
              (paragraph: p, offset: first + text.length), (paragraph: p, offset: match.end + text.length)))
          .caret
          .paragraph;
    }
    p = apply(WoDeleteText((paragraph: p, offset: match.start), (paragraph: p, offset: first))).caret.paragraph;
    return (paragraph: p, offset: match.start + text.length);
  }
}
