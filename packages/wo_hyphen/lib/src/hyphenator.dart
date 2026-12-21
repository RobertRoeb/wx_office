// Liang's hyphenation algorithm.

/// Thrown when a pattern file cannot be read.
class WoHyphenationException implements Exception {
  /// Creates the exception with a [message].
  WoHyphenationException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => 'WoHyphenationException: $message';
}

/// Finds the places where a word of one language may be hyphenated, with
/// Frank Liang's algorithm (as in TeX) and the patterns of that language.
///
/// ```dart
/// final WoHyphenator english = WoHyphenator.parse(text);   // hyph-en-us.woh
/// english.positions('hyphenation');                        // [2, 6]
/// ```
///
/// Results depend only on the patterns, so they are the same on every
/// platform; they can differ from Word, whose dictionaries are not open.
class WoHyphenator {
  WoHyphenator._(this.id, this.leftMin, this.rightMin, this._patterns, this._exceptions, this._maxLength);

  /// Creates a hyphenator from patterns in TeX notation (`a1b`, `.ab3a`)
  /// and exceptions with hyphens (`as-so-ciate`). [leftMin] and
  /// [rightMin] are the fewest characters before the first and after the
  /// last hyphen.
  factory WoHyphenator.fromPatterns(
    Iterable<String> patterns, {
    Iterable<String> exceptions = const <String>[],
    String id = '',
    int leftMin = 2,
    int rightMin = 3,
  }) {
    final Map<String, List<int>> table = <String, List<int>>{};
    int maxLength = 0;
    for (final String pattern in patterns) {
      if (pattern.isEmpty) continue;
      final StringBuffer letters = StringBuffer();
      final List<int> values = <int>[0];
      for (final int c in pattern.runes) {
        if (c >= 0x30 && c <= 0x39) {
          values[values.length - 1] = c - 0x30;
        } else {
          letters.writeCharCode(c);
          values.add(0);
        }
      }
      final String key = letters.toString();
      if (key.isEmpty) throw WoHyphenationException('pattern without letters: $pattern');
      table[key] = values;
      final int length = key.runes.length;
      if (length > maxLength) maxLength = length;
    }
    final Map<String, List<int>> exceptionTable = <String, List<int>>{};
    for (final String exception in exceptions) {
      if (exception.isEmpty) continue;
      final List<int> positions = <int>[];
      int index = 0;
      final StringBuffer word = StringBuffer();
      for (final int c in exception.runes) {
        if (c == 0x2D) {
          positions.add(index);
        } else {
          word.writeCharCode(c);
          index++;
        }
      }
      exceptionTable[word.toString()] = positions;
    }
    return WoHyphenator._(id, leftMin, rightMin, table, exceptionTable, maxLength);
  }

  /// Reads a pattern file made by `tool/build_patterns.dart` (`.woh`):
  /// comment lines (`%`, the licence of the patterns), then
  /// `wo-hyphen 1`, `id <id>`, `hyphenmin <left> <right>`, `patterns`
  /// followed by one pattern per line, and `exceptions` followed by one
  /// word per line.
  ///
  /// Throws [WoHyphenationException] if [text] is not such a file.
  factory WoHyphenator.parse(String text) {
    String? id;
    int? left;
    int? right;
    final List<String> patterns = <String>[];
    final List<String> exceptions = <String>[];
    List<String>? target;
    bool header = false;
    for (final String raw in text.split('\n')) {
      final String line = raw.trim();
      if (line.isEmpty || line.startsWith('%')) continue;
      if (!header) {
        if (line != 'wo-hyphen 1') throw WoHyphenationException('not a wxoffice pattern file');
        header = true;
        continue;
      }
      if (line == 'patterns') {
        target = patterns;
      } else if (line == 'exceptions') {
        target = exceptions;
      } else if (target != null) {
        target.add(line);
      } else if (line.startsWith('id ')) {
        id = line.substring(3).trim();
      } else if (line.startsWith('hyphenmin ')) {
        final List<String> values = line.substring(10).trim().split(RegExp(r'\s+'));
        if (values.length == 2) {
          left = int.tryParse(values[0]);
          right = int.tryParse(values[1]);
        }
      }
    }
    if (!header || id == null || left == null || right == null || patterns.isEmpty) {
      throw WoHyphenationException('incomplete pattern file');
    }
    return WoHyphenator.fromPatterns(patterns, exceptions: exceptions, id: id, leftMin: left, rightMin: right);
  }

  /// The id of the patterns, e.g. `de-1996`.
  final String id;

  /// The fewest characters before the first hyphen.
  final int leftMin;

  /// The fewest characters after the last hyphen.
  final int rightMin;

  final Map<String, List<int>> _patterns;
  final Map<String, List<int>> _exceptions;
  final int _maxLength;

  /// Number of patterns.
  int get patternCount => _patterns.length;

  /// The places where [word] may be hyphenated, as offsets into [word]
  /// (UTF-16 code units, the hyphen goes before the character there),
  /// ascending. [word] should be letters only, without punctuation; case
  /// does not matter.
  List<int> positions(String word) {
    final List<int> runes = word.runes.toList();
    final int n = runes.length;
    if (n < leftMin + rightMin) return const <int>[];
    final List<int> lower = <int>[for (final int c in runes) _lower(c)];
    final String key = String.fromCharCodes(lower);
    // Break positions as rune indices: k means between runes k-1 and k.
    List<int>? breaks = _exceptions[key];
    if (breaks == null) {
      final List<int> dotted = <int>[0x2E, ...lower, 0x2E];
      final List<int> values = List<int>.filled(dotted.length + 1, 0);
      for (int start = 0; start < dotted.length; start++) {
        final int end = start + _maxLength < dotted.length ? start + _maxLength : dotted.length;
        for (int stop = start + 1; stop <= end; stop++) {
          final List<int>? pattern = _patterns[String.fromCharCodes(dotted, start, stop)];
          if (pattern == null) continue;
          for (int i = 0; i < pattern.length; i++) {
            if (pattern[i] > values[start + i]) values[start + i] = pattern[i];
          }
        }
      }
      // values[i] lies before dotted[i]; dotted[k + 1] is runes[k].
      breaks = <int>[
        for (int k = 1; k < n; k++)
          if (values[k + 1].isOdd) k,
      ];
    }
    final List<int> result = <int>[];
    int offset = 0;
    int k = 0;
    for (final int b in breaks) {
      if (b < leftMin || b > n - rightMin) continue;
      while (k < b) {
        offset += runes[k] > 0xFFFF ? 2 : 1;
        k++;
      }
      result.add(offset);
    }
    return result;
  }

  /// [word] with [hyphen] at every place where it may be hyphenated.
  String hyphenate(String word, {String hyphen = '-'}) {
    final StringBuffer out = StringBuffer();
    int last = 0;
    for (final int p in positions(word)) {
      out
        ..write(word.substring(last, p))
        ..write(hyphen);
      last = p;
    }
    out.write(word.substring(last));
    return out.toString();
  }

  static int _lower(int c) {
    if (c >= 0x41 && c <= 0x5A) return c + 0x20;
    if (c < 0x80) return c;
    final String lower = String.fromCharCode(c).toLowerCase();
    final List<int> runes = lower.runes.toList();
    return runes.length == 1 ? runes.first : c;
  }
}
