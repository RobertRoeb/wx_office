// Prepares the pattern files of wo_hyphen from hyph-utf8.
//
//   dart run tool/build_patterns.dart DIR
//
// DIR holds, per id of woHyphenationPatternIds, the files of hyph-utf8
// (https://github.com/hyphenation/tex-hyphen, hyph-utf8/tex/generic/
// hyph-utf8/patterns): hyph-<id>.tex (for the licence header and the
// hyphen minimums), hyph-<id>.pat.txt and, if there is one,
// hyph-<id>.hyp.txt. Writes data/hyph-<id>.woh and checks that it reads
// back. Copy the files to apps/office/lib/assets/hyphen afterwards, see
// data/README.md.

import 'dart:io';

import 'package:wo_hyphen/wo_hyphen.dart';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/build_patterns.dart DIR');
    exitCode = 64;
    return;
  }
  final String dir = args.first;
  for (final String id in woHyphenationPatternIds) {
    final File tex = File('$dir/hyph-$id.tex');
    final File pat = File('$dir/hyph-$id.pat.txt');
    final File hyp = File('$dir/hyph-$id.hyp.txt');
    if (!tex.existsSync() || !pat.existsSync()) {
      stderr.writeln('missing hyph-$id.tex or hyph-$id.pat.txt in $dir');
      exitCode = 1;
      return;
    }
    // The comment block at the start of the .tex file: source, authors,
    // version, licence. It is kept word for word (the licences ask for it).
    final List<String> header = <String>[];
    for (final String line in tex.readAsLinesSync()) {
      if (!line.startsWith('%')) break;
      header.add(line);
    }
    final ({int left, int right}) mins = _hyphenMins(header);
    final List<String> patterns = _words(pat.readAsStringSync());
    final List<String> exceptions = hyp.existsSync() ? _words(hyp.readAsStringSync()) : <String>[];
    final StringBuffer out = StringBuffer()
      ..writeln('% Hyphenation patterns for wxoffice (wo_hyphen), made by')
      ..writeln('% tool/build_patterns.dart from hyph-$id.tex, hyph-$id.pat.txt')
      ..writeln('% and hyph-$id.hyp.txt of hyph-utf8. Header of hyph-$id.tex:')
      ..writeln('%')
      ..writeAll(header.map((String l) => '$l\n'))
      ..writeln('wo-hyphen 1')
      ..writeln('id $id')
      ..writeln('hyphenmin ${mins.left} ${mins.right}')
      ..writeln('patterns')
      ..writeAll(patterns.map((String p) => '$p\n'))
      ..writeln('exceptions')
      ..writeAll(exceptions.map((String e) => '$e\n'));
    final String text = out.toString();
    final WoHyphenator check = WoHyphenator.parse(text);
    if (check.patternCount != patterns.toSet().length) throw StateError('patterns of $id lost');
    File('data/hyph-$id.woh').writeAsStringSync(text);
    stdout.writeln('$id: ${patterns.length} patterns, ${exceptions.length} exceptions, '
        'hyphenmin ${mins.left} ${mins.right}, ${text.length} characters');
  }
}

List<String> _words(String text) =>
    text.split(RegExp(r'\s+')).where((String w) => w.isNotEmpty && !w.startsWith('%')).toList();

// hyphenmins: typesetting (else generation): left, right.
({int left, int right}) _hyphenMins(List<String> header) {
  final Map<String, Map<String, int>> sections = <String, Map<String, int>>{};
  String? section;
  bool inMins = false;
  for (final String raw in header) {
    final String line = raw.substring(1);
    final String trimmed = line.trim();
    if (trimmed == 'hyphenmins:') {
      inMins = true;
      continue;
    }
    if (!inMins) continue;
    final int indent = line.length - line.trimLeft().length;
    if (indent <= 1 && trimmed.isNotEmpty) break;
    if (trimmed.endsWith(':')) {
      section = trimmed.substring(0, trimmed.length - 1);
    } else if (section != null && trimmed.contains(':')) {
      final List<String> kv = trimmed.split(':');
      final int? value = int.tryParse(kv[1].trim());
      if (value != null) (sections[section] ??= <String, int>{})[kv[0].trim()] = value;
    }
  }
  final Map<String, int> mins = sections['typesetting'] ?? sections['generation'] ?? <String, int>{};
  return (left: mins['left'] ?? 2, right: mins['right'] ?? 3);
}
