// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Breaking text into lines for the panes that draw their text themselves.

/// The lines of [text] that are at most [width] pixels wide; [measure] returns
/// the width of a text. A word that is wider is broken.
List<String> woWrapText(String text, int width, int Function(String text) measure) {
  final List<String> result = <String>[];
  bool fits(String s) => measure(s) <= width;
  for (final String paragraph in text.split('\n')) {
    String line = '';
    for (String word in paragraph.split(' ')) {
      final String longer = line.isEmpty ? word : '$line $word';
      if (fits(longer)) {
        line = longer;
        continue;
      }
      if (line.isNotEmpty) result.add(line);
      while (!fits(word) && word.length > 1) {
        int n = word.length - 1;
        while (n > 1 && !fits(word.substring(0, n))) {
          n--;
        }
        result.add(word.substring(0, n));
        word = word.substring(n);
      }
      line = word;
    }
    result.add(line);
  }
  return result;
}
