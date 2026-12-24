// Batch test: runs a folder of real .docx files through wxoffice and
// compares the result with Word (or LibreOffice).
//
//   dart run tool/batch.dart [--with word|libreoffice|none] [--out DIR] [--text] FILE|DIR ...
//
// For every document:
//   save    the four modes of wo_docx:roundtrip (copy, xml, edit, type)
//   layout  lays out all pages (without exception, within two minutes)
//   open    Word opens a copy saved by wxoffice, with the same text as the original
//   pages   Word's PDF of the original has as many pages as our layout
//   lines   how many of Word's lines are on the same page with the same line
//           breaks; words: how many words are on the same page (both without
//           regard to positions within the page)
//
// --with none (the default) does only the first two. The originals are only
// read: Word and LibreOffice get copies, which are deleted afterwards.
// With --with word, Word must have no document open, so that none is
// touched; macOS only (word_export.applescript, pdf_lines.swift).
//
// Writes report.md and report.json to DIR (default build/batch, not in git).
// They hold file names and numbers but no text of the documents, unless
// --text is given (then the first differing lines too).
//
// Exit code 1 if a document failed in save, layout or open. Differences in
// pages and lines are only reported.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_hyphen/wo_hyphen.dart';
import 'package:wo_layout/wo_layout.dart';

import '../../wo_docx/bin/roundtrip.dart' show roundTrip, roundTripMarker, roundTripModes;

/// A line as it is seen on a page: the text at the same height, in all
/// columns and cells.
typedef VisualLine = ({int page, String text});

const Duration _ownTimeout = Duration(minutes: 2);
const Duration _otherTimeout = Duration(minutes: 3);

/// What a document uses that matters for its layout or for saving, with the
/// text in the XML that shows it.
final Map<String, RegExp> _features = <String, RegExp>{
  'tables': RegExp('<w:tbl[ >]'),
  'floating objects': RegExp('<wp:anchor[ >]'),
  'text boxes': RegExp('<w:txbxContent[ >]'),
  'VML': RegExp('<w:pict[ />]'),
  'charts': RegExp('<c:chart[ />]'),
  'SmartArt': RegExp('<dgm:relIds[ />]'),
  'formulas': RegExp('<m:oMath[ >]'),
  'OLE objects': RegExp('<w:object[ >]'),
  'tracked changes': RegExp('<w:(ins|del|moveFrom|moveTo) '),
  'comments': RegExp('<w:commentReference[ />]'),
  'footnotes': RegExp('<w:(footnote|endnote)Reference[ />]'),
  'fields': RegExp('<w:(instrText|fldSimple)[ >]'),
  'content controls': RegExp('<w:sdt[ >]'),
  'columns': RegExp('<w:cols [^>]*w:num="[2-9]'),
  'right to left': RegExp('<w:(bidi|rtl)(?![^>]*"(0|false|off)")[ />]'),
};

Future<void> main(List<String> args) async {
  String engine = 'none';
  String out = 'build/batch';
  bool withText = false;
  final List<String> inputs = <String>[];
  for (int i = 0; i < args.length; i++) {
    final String arg = args[i];
    if (arg == '--with' && i + 1 < args.length) {
      engine = args[++i];
    } else if (arg == '--out' && i + 1 < args.length) {
      out = args[++i];
    } else if (arg == '--text') {
      withText = true;
    } else if (arg.startsWith('-')) {
      _usage();
    } else {
      inputs.add(arg);
    }
  }
  if (inputs.isEmpty || !<String>['none', 'word', 'libreoffice'].contains(engine)) _usage();

  final List<File> files = <File>[
    for (final String input in inputs)
      if (FileSystemEntity.isDirectorySync(input))
        ...Directory(input).listSync(recursive: true, followLinks: false).whereType<File>().where((File f) =>
            f.path.toLowerCase().endsWith('.docx') && !f.uri.pathSegments.last.startsWith(RegExp(r'~\$|\.')))
      else
        File(input),
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    stderr.writeln('no .docx files found');
    exit(64);
  }

  final _Engine? other = engine == 'none' ? null : await _Engine.start(engine);
  final List<Map<String, Object?>?> done = List<Map<String, Object?>?>.filled(files.length, null);
  int next = 0;
  Future<void> work() async {
    while (next < files.length) {
      final int index = next++;
      final Map<String, Object?> result = done[index] = await _check(files[index], other, withText);
      stdout.writeln('${_failed(result) ? 'FAIL' : 'ok  '} ${_summary(result)}');
      for (final String problem in result['problems']! as List<String>) {
        stdout.writeln('       $problem');
      }
    }
  }

  try {
    // Word takes one document at a time.
    final int workers = engine == 'word' ? 1 : min(4, max(1, Platform.numberOfProcessors ~/ 2));
    await Future.wait(<Future<void>>[for (int i = 0; i < workers; i++) work()]);
  } finally {
    await other?.stop();
  }
  final List<Map<String, Object?>> results = done.nonNulls.toList();

  Directory(out).createSync(recursive: true);
  File('$out/report.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
  File('$out/report.md').writeAsStringSync(_report(results, engine));
  final int failed = results.where(_failed).length;
  stdout.writeln('${results.length} documents, $failed failed; $out/report.md');
  exitCode = failed == 0 ? 0 : 1;
}

Never _usage() {
  stderr.writeln('usage: dart run tool/batch.dart [--with word|libreoffice|none] [--out DIR] [--text] FILE|DIR ...');
  exit(64);
}

// ------------------------------------------------------------ one document

bool _failed(Map<String, Object?> result) => (result['problems']! as List<String>).isNotEmpty;

Future<Map<String, Object?>> _check(File file, _Engine? other, bool withText) async {
  final List<String> problems = <String>[];
  final Map<String, Object?> result = <String, Object?>{'file': file.path, 'problems': problems};
  final Uint8List bytes;
  try {
    bytes = file.readAsBytesSync();
  } on FileSystemException catch (e) {
    problems.add('read: ${e.message}');
    return result;
  }
  final Map<String, Object?> own = await _inIsolate(bytes);
  problems.addAll(own['problems']! as List<String>);
  result['features'] = own['features'];
  result['unsupportedFonts'] = own['fonts'];
  final List<VisualLine>? ours = own['lines'] as List<VisualLine>?;
  result['pages'] = own['pages'];
  result['layoutMs'] = own['ms'];
  if (other == null) return result;

  final _Export original;
  try {
    original = await other.export(bytes, pdf: true);
  } on _EngineException catch (e) {
    // Nothing to compare with: says nothing about wxoffice.
    result['note'] = '${other.name} does not open the original: ${e.message}';
    return result;
  }
  final Uint8List? saved = own['saved'] as Uint8List?;
  if (saved != null) {
    try {
      final _Export again = await other.export(saved, pdf: false);
      if (_normalText(again.text.replaceAll(roundTripMarker, '')) != _normalText(original.text)) {
        problems.add('open: ${other.name} reads another text from the saved file');
      }
    } on _EngineException catch (e) {
      problems.add('open: ${other.name} does not open the saved file: ${e.message}');
    }
  }
  result['otherPages'] = original.pages;
  if (ours != null) result.addAll(compareLines(ours, original.lines, withText: withText));
  return result;
}

String _normalText(String text) => text.replaceAll(RegExp(r'[\s\u0000-\u001f]+'), '');

/// Runs [_own] in an isolate of its own, so that a document that never
/// ends can be given up.
Future<Map<String, Object?>> _inIsolate(Uint8List bytes) async {
  final ReceivePort port = ReceivePort();
  final Isolate isolate = await Isolate.spawn(_own, (bytes, port.sendPort), onError: port.sendPort);
  try {
    final Object? message = await port.first.timeout(_ownTimeout);
    if (message is Map<String, Object?>) return message;
    return <String, Object?>{
      'problems': <String>['crash: ${(message! as List<Object?>).first}'],
    };
  } on TimeoutException {
    return <String, Object?>{
      'problems': <String>['no result after ${_ownTimeout.inMinutes} minutes'],
    };
  } finally {
    isolate.kill(priority: Isolate.immediate);
    port.close();
  }
}

void _own((Uint8List, SendPort) message) {
  final (Uint8List bytes, SendPort port) = message;
  final List<String> problems = <String>[];
  final Map<String, Object?> result = <String, Object?>{'problems': problems};
  for (final String mode in roundTripModes) {
    final ({List<String> problems, Uint8List? saved}) r = roundTrip(bytes, mode);
    problems.addAll(r.problems.map((String p) => 'save ($mode): $p'));
    if (mode == 'type') result['saved'] = r.saved;
  }
  try {
    result['features'] = featuresOf(WoDocxPackage.read(bytes));
    final Stopwatch watch = Stopwatch()..start();
    final WoDocument document = WoDocument.read(bytes);
    final WoDocumentLayout layout = woLayoutDocument(document, hyphenation: WoHyphenation.of(document, _hyphenator));
    result['ms'] = watch.elapsedMilliseconds;
    result['pages'] = layout.pages.length;
    result['lines'] = visualLines(layout);
    result['fonts'] = _otherFonts(layout);
  } on Object catch (e) {
    problems.add('layout: $e');
  }
  port.send(result);
}

final Map<String, WoHyphenator?> _hyphenators = <String, WoHyphenator?>{};

WoHyphenator? _hyphenator(String language) {
  final String? id = woHyphenationPatternsFor(language);
  if (id == null) return null;
  return _hyphenators[id] ??=
      WoHyphenator.parse(File.fromUri(Platform.script.resolve('../../wo_hyphen/data/hyph-$id.woh')).readAsStringSync());
}

/// Which of the features that matter the text parts of [package] use.
List<String> featuresOf(WoDocxPackage package) {
  final RegExp story = RegExp(r'^word/(document\d*|header\d*|footer\d*|footnotes|endnotes)\.xml$');
  final List<String> texts = <String>[
    for (final String part in package.partNames)
      if (story.hasMatch(part)) utf8.decode(package.bytesOf(part)!, allowMalformed: true),
  ];
  return <String>[
    for (final MapEntry<String, RegExp> feature in _features.entries)
      if (texts.any(feature.value.hasMatch)) feature.key,
  ];
}

/// The fonts of the document without a metric compatible one: their lines
/// break elsewhere.
List<String> _otherFonts(WoDocumentLayout layout) => <String>{
      for (final WoPage page in layout.pages)
        for (final WoPlacedContent content in page.contents)
          for (final WoPlacedLine line in content.lines)
            for (final WoLayoutBox box in line.line.boxes)
              if (box.kind == WoBoxKind.text && woFontMetrics(box.format.font) == null) box.format.font,
    }.toList()
      ..sort();

// ------------------------------------------------------------- comparison

/// The lines of all parts of the pages (text, headers, notes, cells) as they
/// are seen, grouped by height as in pdf_lines.swift.
List<VisualLine> visualLines(WoDocumentLayout layout) {
  final List<VisualLine> result = <VisualLine>[];
  for (final WoPage page in layout.pages) {
    final List<({int top, int bottom, int x, int right, String text})> boxes = <({int top, int bottom, int x, int right, String text})>[
      for (final WoPlacedContent content in page.contents)
        for (final WoPlacedLine placed in content.lines)
          if (!placed.clipped)
            for (final WoLayoutBox box in placed.line.boxes)
              if (box.text.trim().isNotEmpty && box.kind != WoBoxKind.space && box.kind != WoBoxKind.object)
                (
                  top: placed.y + placed.line.baseline - box.baselineShift - box.fontSize * 8,
                  bottom: placed.y + placed.line.baseline - box.baselineShift + box.fontSize * 2,
                  x: placed.x + box.x,
                  right: placed.x + box.x + box.width,
                  text: box.text,
                ),
    ];
    final List<_Row> rows = <_Row>[];
    for (final ({int top, int bottom, int x, int right, String text}) box in boxes) {
      final int middle = (box.top + box.bottom) ~/ 2;
      final _Row row = rows.firstWhere((_Row r) => middle >= r.top && middle <= r.bottom, orElse: () {
        final _Row added = _Row(box.top, box.bottom);
        rows.add(added);
        return added;
      });
      row.top = min(row.top, box.top);
      row.boxes.add((x: box.x, right: box.right, text: box.text));
    }
    rows.sort((_Row a, _Row b) => a.top.compareTo(b.top));
    for (final _Row row in rows) {
      row.boxes.sort((_Box a, _Box b) => a.x.compareTo(b.x));
      final StringBuffer text = StringBuffer();
      int? right;
      for (final _Box box in row.boxes) {
        // a word with several formats has no gap inside (0.8 pt, as in pdf_lines.swift)
        if (right != null && box.x - right > 16) text.write(' ');
        text.write(box.text);
        right = box.right;
      }
      result.add((page: page.number, text: text.toString()));
    }
  }
  return result;
}

typedef _Box = ({int x, int right, String text});

class _Row {
  _Row(this.top, this.bottom);
  int top;
  final int bottom;
  final List<_Box> boxes = <_Box>[];
}

// Only letters and digits count: bullets, leaders and quotation marks come
// out of a PDF in many ways.
String _letters(String text) => text
    .replaceAll('\ufb00', 'ff')
    .replaceAll('\ufb01', 'fi')
    .replaceAll('\ufb02', 'fl')
    .replaceAll('\ufb03', 'ffi')
    .replaceAll('\ufb04', 'ffl')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Compares our lines with those of the other program: `lines` and `words`
/// are the share (0 to 1) of its lines and words that we have on the same
/// page, `firstDifference` the first page with another line. Without text
/// there is nothing to compare: no result.
Map<String, Object?> compareLines(List<VisualLine> ours, List<VisualLine> theirs, {bool withText = false}) {
  final Map<(int, String), int> lines = <(int, String), int>{};
  final Map<(int, String), int> words = <(int, String), int>{};
  void add(Map<(int, String), int> to, int page, String text) => to[(page, text)] = (to[(page, text)] ?? 0) + 1;
  bool take(Map<(int, String), int> from, int page, String text) {
    final int count = from[(page, text)] ?? 0;
    if (count == 0) return false;
    from[(page, text)] = count - 1;
    return true;
  }

  int extra = 0;
  for (final VisualLine line in ours) {
    final String text = _letters(line.text);
    if (text.isEmpty) continue;
    extra++;
    add(lines, line.page, text);
    for (final String word in line.text.split(' ')) {
      if (_letters(word).isNotEmpty) add(words, line.page, _letters(word));
    }
  }
  int lineCount = 0;
  int sameLines = 0;
  int wordCount = 0;
  int sameWords = 0;
  int? firstDifference;
  final List<String> missing = <String>[];
  for (final VisualLine line in theirs) {
    final String text = _letters(line.text);
    if (text.isEmpty) continue;
    lineCount++;
    if (take(lines, line.page, text)) {
      sameLines++;
      extra--;
    } else {
      firstDifference ??= line.page;
      if (missing.length < 10) missing.add('page ${line.page}: ${line.text}');
    }
    for (final String word in line.text.split(' ')) {
      if (_letters(word).isEmpty) continue;
      wordCount++;
      if (take(words, line.page, _letters(word))) sameWords++;
    }
  }
  if (lineCount == 0) return <String, Object?>{'extraLines': extra};
  return <String, Object?>{
    'lines': sameLines / lineCount,
    'words': wordCount == 0 ? 1.0 : sameWords / wordCount,
    'lineCount': lineCount,
    'extraLines': extra,
    'firstDifference': firstDifference,
    if (withText) 'missingLines': missing,
  };
}

// ---------------------------------------------------------- other programs

class _EngineException implements Exception {
  _EngineException(this.message);
  final String message;
}

typedef _Export = ({String text, List<VisualLine> lines, int pages});

/// Word or LibreOffice: opens a document, gives its text and its lines.
class _Engine {
  _Engine._(this.name, this._work, this._pdfLines, this._temp, this._quitWord);

  final String name;
  final Directory _work; // copies for the program
  final Directory _temp; // of this tool
  final String _pdfLines;
  final bool _quitWord; // not if the user started it
  int _count = 0;
  bool _givenUp = false;
  final List<String> _profiles = <String>[]; // of LibreOffice, not in use

  static const String _soffice = '/Applications/LibreOffice.app/Contents/MacOS/soffice';

  static Future<_Engine> start(String name) async {
    if (!Platform.isMacOS) _stop('--with $name works on macOS only');
    final Directory temp = Directory.systemTemp.createTempSync('wxoffice_batch');
    Directory work = temp;
    bool quitWord = true;
    if (name == 'word') {
      if (_wordRuns()) {
        final ProcessResult count = Process.runSync('osascript', <String>[
          '-e',
          'with timeout of 20 seconds\ntell application "Microsoft Word" to return count of documents\nend timeout',
        ]);
        if (count.exitCode != 0) _stop('Word does not answer: ${count.stderr}');
        if ((count.stdout as String).trim() != '0') _stop('Word has documents open: close them first, so that none is touched');
        quitWord = false;
      }
      // Word opens files in its own folder without asking for access.
      final Directory home =
          Directory('${Platform.environment['HOME']}/Library/Containers/com.microsoft.Word/Data/Documents');
      if (!home.existsSync()) _stop('Word is not installed, or was never started');
      work = home.createTempSync('wxoffice_batch');
    } else if (!File(_soffice).existsSync()) {
      _stop('LibreOffice is not installed');
    }
    final String pdfLines = '${temp.path}/pdf_lines';
    final ProcessResult compiled = Process.runSync(
        'swiftc', <String>['-O', Platform.script.resolve('pdf_lines.swift').toFilePath(), '-o', pdfLines]);
    final _Engine engine = _Engine._(name == 'word' ? 'Word' : 'LibreOffice', work, pdfLines, temp, quitWord);
    if (compiled.exitCode != 0) {
      await engine.stop();
      _stop('swiftc: ${compiled.stderr}');
    }
    return engine;
  }

  static Never _stop(String message) {
    stderr.writeln(message);
    exit(69);
  }

  static bool _wordRuns() => Process.runSync('pgrep', <String>['-x', 'Microsoft Word']).exitCode == 0;

  Future<_Export> export(Uint8List docx, {required bool pdf}) async {
    if (_givenUp) throw _EngineException('given up after an earlier document');
    final String base = '${_work.path}/d${_count++}';
    final String profile = _profiles.isEmpty ? '${_temp.path}/profile$_count' : _profiles.removeLast();
    File('$base.docx').writeAsBytesSync(docx);
    try {
      if (name == 'Word') {
        await _run('osascript', <String>[
          Platform.script.resolve('word_export.applescript').toFilePath(),
          '$base.docx',
          '$base.txt',
          if (pdf) '$base.pdf' else '-',
        ]);
      } else {
        for (final String format in <String>['txt:Text (encoded):UTF8', if (pdf) 'pdf']) {
          await _run(_soffice, <String>[
            '-env:UserInstallation=file://$profile',
            '--headless',
            '--convert-to',
            format,
            '--outdir',
            _work.path,
            '$base.docx',
          ]);
        }
      }
      if (!File('$base.txt').existsSync() || (pdf && !File('$base.pdf').existsSync())) {
        throw _EngineException('no result');
      }
      final String text = File('$base.txt').readAsStringSync();
      if (!pdf) return (text: text, lines: <VisualLine>[], pages: 0);
      final List<String> out = const LineSplitter().convert(await _run(_pdfLines, <String>['$base.pdf']));
      return (
        text: text,
        lines: <VisualLine>[
          for (final List<String> l in out.map((String l) => l.split('\t')))
            if (l.length >= 3) (page: int.parse(l[0]), text: l.sublist(2).join(' ')),
        ],
        pages: int.parse(out.firstWhere((String l) => l.startsWith('pages ')).substring(6)),
      );
    } finally {
      _profiles.add(profile);
      for (final String end in <String>['docx', 'txt', 'pdf']) {
        final File f = File('$base.$end');
        if (f.existsSync()) f.deleteSync();
      }
    }
  }

  Future<String> _run(String program, List<String> args) async {
    final Process process = await Process.start(program, args);
    final Future<String> out = process.stdout.transform(const Utf8Decoder(allowMalformed: true)).join();
    final Future<String> err = process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    final int code = await process.exitCode.timeout(_otherTimeout, onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return -1;
    });
    // A dialog in Word would stop every further document, too.
    if (code == -1 && name == 'Word') _givenUp = true;
    if (code == -1) throw _EngineException('no answer after ${_otherTimeout.inMinutes} minutes (a dialog?)');
    if (code != 0) throw _EngineException((await err).trim().split('\n').last);
    return out;
  }

  /// Quits Word (started by this tool) if it has no document open, and
  /// deletes the copies.
  Future<void> stop() async {
    if (name == 'Word' && _quitWord && !_givenUp && _wordRuns()) {
      Process.runSync('osascript', <String>[
        '-e',
        'tell application "Microsoft Word" to if (count of documents) is 0 then quit saving no',
      ]);
    }
    if (_work.existsSync()) _work.deleteSync(recursive: true);
    if (_temp.existsSync()) _temp.deleteSync(recursive: true);
  }
}

// ----------------------------------------------------------------- report

String _percent(Object? share) => share is double ? '${(share * 1000).floor() / 10} %' : '–';

String _summary(Map<String, Object?> r) => <String>[
      r['file']! as String,
      'pages ${r['pages'] ?? '–'}${r['otherPages'] == null ? '' : ' (other: ${r['otherPages']})'}',
      if (r['lines'] != null) 'lines ${_percent(r['lines'])}, words ${_percent(r['words'])}',
      if (r['note'] != null) r['note']! as String,
    ].join('  ');

String _report(List<Map<String, Object?>> results, String engine) {
  final StringBuffer out = StringBuffer('# Batch test\n\n');
  final List<Map<String, Object?>> compared = <Map<String, Object?>>[
    for (final Map<String, Object?> r in results) if (r['lines'] != null) r,
  ];
  out.writeln('- ${results.length} documents, compared with: $engine');
  out.writeln('- failed (save, layout, open): ${results.where(_failed).length}');
  if (compared.isNotEmpty) {
    final int samePages = compared.where((Map<String, Object?> r) => r['pages'] == r['otherPages']).length;
    final int same = compared.where((Map<String, Object?> r) => r['lines'] == 1.0 && r['pages'] == r['otherPages']).length;
    out.writeln('- same number of pages: $samePages of ${compared.length}');
    out.writeln('- all lines on the same page with the same breaks: $same of ${compared.length}');
  }

  // Worst first; the features they share show what to work on.
  final List<Map<String, Object?>> sorted = <Map<String, Object?>>[...results]..sort((Map<String, Object?> a, Map<String, Object?> b) {
      if (_failed(a) != _failed(b)) return _failed(a) ? -1 : 1;
      return ((a['lines'] as double?) ?? 2).compareTo((b['lines'] as double?) ?? 2);
    });
  out.writeln('\n| Document | Result | Pages | Other | Lines | Words | First difference | Features | Fonts replaced |');
  out.writeln('|---|---|---|---|---|---|---|---|---|');
  String cell(Object? value) => (value is List ? value.join(', ') : '${value ?? '–'}').replaceAll('|', r'\|');
  for (final Map<String, Object?> r in sorted) {
    out.writeln('| ${<Object?>[
      r['file'],
      if (_failed(r)) 'FAILED' else 'ok',
      r['pages'],
      r['otherPages'],
      _percent(r['lines']),
      _percent(r['words']),
      if (r['firstDifference'] != null) 'page ${r['firstDifference']}' else null,
      r['features'],
      r['unsupportedFonts'],
    ].map(cell).join(' | ')} |');
  }

  if (compared.isNotEmpty) {
    out.writeln('\n| Feature | Documents | Lines (mean) |\n|---|---|---|');
    for (final String feature in <String>[..._features.keys, 'fonts replaced']) {
      final List<double> shares = <double>[
        for (final Map<String, Object?> r in compared)
          if (feature == 'fonts replaced'
              ? (r['unsupportedFonts'] as List<String>?)?.isNotEmpty ?? false
              : (r['features'] as List<String>?)?.contains(feature) ?? false)
            r['lines']! as double,
      ];
      if (shares.isEmpty) continue;
      out.writeln('| $feature | ${shares.length} | ${_percent(shares.reduce((double a, double b) => a + b) / shares.length)} |');
    }
  }

  for (final Map<String, Object?> r in sorted) {
    final List<String> lines = <String>[
      ...r['problems']! as List<String>,
      ?r['note'] as String?,
      ...?r['missingLines'] as List<String>?,
    ];
    if (lines.isEmpty) continue;
    out.writeln('\n## ${r['file']}\n');
    for (final String line in lines) {
      out.writeln('- $line');
    }
  }
  return out.toString();
}
