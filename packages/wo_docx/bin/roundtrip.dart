// Round trip tool: reads .docx files, writes them again and checks that
// nothing was lost.
//
//   dart run wo_docx:roundtrip [--mode copy|xml|edit|type|all] [--out DIR] FILE|DIR ...
//
// Modes:
//   copy  read and save without changes: every part must keep its bytes.
//   xml   every XML part parsed and written again from its tree: equal as
//         XML (see woComparePackages), every other part byte for byte.
//   edit  through the model: every run of the body bold, the text of every
//         text-only run set again, missing paragraph ids added. The text of
//         the body must stay, every run must be bold, all paragraph ids valid
//         and unique, and every part the model did not change must keep its
//         bytes.
//   type  as a user: roundTripMarker typed into every third paragraph of the
//         body. All other blocks of the body must stay equal as XML (apart
//         from added paragraph ids), every part without text byte for byte,
//         and undoing everything must bring the text back.
//   all   the four modes one after the other (default).
//
// With --out the written files are kept in DIR as NAME.MODE.docx (to open
// them in Word or LibreOffice). A directory argument stands for the .docx
// files in it and its subdirectories. Exit code 1 if a check failed.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

/// The modes of [roundTrip].
const List<String> roundTripModes = <String>['copy', 'xml', 'edit', 'type'];

/// What the mode `type` types; not in any usual document.
const String roundTripMarker = '\u24e6';

void main(List<String> args) {
  List<String> modes = roundTripModes;
  String? out;
  final List<String> inputs = <String>[];
  for (int i = 0; i < args.length; i++) {
    final String arg = args[i];
    if (arg == '--mode' && i + 1 < args.length) {
      final String mode = args[++i];
      if (mode != 'all' && !roundTripModes.contains(mode)) {
        _usage('unknown mode $mode');
      }
      modes = mode == 'all' ? roundTripModes : <String>[mode];
    } else if (arg == '--out' && i + 1 < args.length) {
      out = args[++i];
    } else if (arg == '-h' || arg == '--help') {
      _usage(null);
    } else if (arg.startsWith('-')) {
      _usage('unknown option $arg');
    } else {
      inputs.add(arg);
    }
  }
  if (inputs.isEmpty) {
    _usage('no files given');
  }
  final List<File> files = <File>[];
  for (final String input in inputs) {
    if (FileSystemEntity.isDirectorySync(input)) {
      files.addAll(Directory(input)
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.toLowerCase().endsWith('.docx') && !f.uri.pathSegments.last.startsWith('~\$')));
    } else {
      files.add(File(input));
    }
  }
  files.sort((File a, File b) => a.path.compareTo(b.path));
  if (out != null) {
    Directory(out).createSync(recursive: true);
  }

  int failed = 0;
  for (final File file in files) {
    final String name = file.uri.pathSegments.last;
    final Uint8List bytes;
    try {
      bytes = file.readAsBytesSync();
    } on FileSystemException catch (e) {
      stdout.writeln('FAIL $name: ${e.message}');
      failed++;
      continue;
    }
    for (final String mode in modes) {
      final ({Uint8List? saved, List<String> problems}) result = roundTrip(bytes, mode);
      if (out != null && result.saved != null) {
        final String base = name.substring(0, name.length - '.docx'.length);
        File('$out/$base.$mode.docx').writeAsBytesSync(result.saved!);
      }
      if (result.problems.isEmpty) {
        stdout.writeln('ok   $name ($mode)');
      } else {
        failed++;
        stdout.writeln('FAIL $name ($mode)');
        for (final String problem in result.problems) {
          stdout.writeln('     $problem');
        }
      }
    }
  }
  stdout.writeln('${files.length} files, ${files.length * modes.length - failed} passed, $failed failed');
  exitCode = failed == 0 ? 0 : 1;
}

Never _usage(String? error) {
  if (error != null) {
    stderr.writeln(error);
  }
  stderr.writeln('usage: dart run wo_docx:roundtrip [--mode copy|xml|edit|type|all] [--out DIR] FILE|DIR ...');
  exit(error == null ? 0 : 64);
}

/// Writes [bytes] again in [mode] (one of [roundTripModes]) and checks the result;
/// also used by test/corpus_roundtrip_test.dart.
({Uint8List? saved, List<String> problems}) roundTrip(Uint8List bytes, String mode) {
  try {
    return switch (mode) {
      'copy' => _copy(bytes),
      'xml' => _xml(bytes),
      'type' => _type(bytes),
      _ => _edit(bytes),
    };
  } on Object catch (e) {
    return (saved: null, problems: <String>['$e']);
  }
}

({Uint8List? saved, List<String> problems}) _copy(Uint8List bytes) {
  final Uint8List saved = WoDocxPackage.read(bytes).save();
  return (saved: saved, problems: woComparePackages(WoDocxPackage.read(bytes), WoDocxPackage.read(saved)));
}

({Uint8List? saved, List<String> problems}) _xml(Uint8List bytes) {
  final WoDocxPackage package = WoDocxPackage.read(bytes);
  final Set<String> xmlParts = <String>{
    for (final String part in package.partNames)
      if (!part.endsWith('/') && woIsXmlPartName(part)) part,
  };
  for (final String part in xmlParts) {
    package.xmlOf(part);
    package.markXmlChanged(part);
  }
  final Uint8List saved = package.save();
  return (
    saved: saved,
    problems: woComparePackages(WoDocxPackage.read(bytes), WoDocxPackage.read(saved), changedXml: xmlParts),
  );
}

({Uint8List? saved, List<String> problems}) _edit(Uint8List bytes) {
  final WoDocument document = WoDocument.read(bytes);
  final String text = document.text;
  for (final WoParagraph paragraph in document.paragraphs) {
    for (final WoRun run in paragraph.runs) {
      run.properties.bold = true;
      if (run.isTextOnly) {
        run.text = run.text;
      }
    }
  }
  final Uint8List saved = document.save();
  final Set<String> changed = <String>{
    for (final String part in document.package.partNames)
      if (document.package.isChanged(part)) part,
  };

  final List<String> problems = <String>[];
  final WoDocument again = WoDocument.read(saved);
  if (again.text != text) {
    problems.add('text of the body changed');
  }
  int notBold = 0;
  for (final WoParagraph paragraph in again.paragraphs) {
    for (final WoRun run in paragraph.runs) {
      if (run.properties.bold != true) {
        notBold++;
      }
    }
  }
  if (notBold > 0) {
    problems.add('$notBold runs not bold');
  }
  final int idsGiven = again.ensureParaIds();
  if (idsGiven > 0) {
    problems.add('$idsGiven paragraph ids missing, invalid or not unique');
  }
  // the parts the model changed are checked above; all others keep their bytes
  problems.addAll(woComparePackages(WoDocxPackage.read(bytes), WoDocxPackage.read(saved), changedXml: changed)
      .where((String line) => !changed.any((String part) => line.startsWith('$part: XML differs'))));
  return (saved: saved, problems: problems);
}

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';

({Uint8List? saved, List<String> problems}) _type(Uint8List bytes) {
  final WoDocument document = WoDocument.read(bytes);
  final String text = document.text;
  if (text.contains(roundTripMarker)) {
    return (saved: null, problems: <String>['the document already has the marker $roundTripMarker']);
  }
  final WoHistory history = WoHistory(document);
  final List<WoBlock> blocks = document.body.blocks;
  final Set<int> edited = <int>{};
  final List<String> problems = <String>[];
  int count = 0;
  for (int i = 0; i < blocks.length; i++) {
    final WoBlock block = blocks[i];
    if (block is! WoParagraph || count++ % 3 != 0) {
      continue;
    }
    final String old = block.text;
    int at = old.length ~/ 3;
    if (at > 0 && old.codeUnitAt(at) >= 0xDC00 && old.codeUnitAt(at) <= 0xDFFF) {
      at--; // not into a surrogate pair
    }
    try {
      history.apply(WoInsertText(block, at, roundTripMarker), label: 'Typing');
      edited.add(i);
    } on Object catch (e) {
      problems.add('typing into block $i: $e');
    }
  }
  final Uint8List saved = document.save();

  final WoDocxPackage before = WoDocxPackage.read(bytes);
  final WoDocxPackage after = WoDocxPackage.read(saved);
  if (WoDocument.read(saved).text.replaceAll(roundTripMarker, '') != text) {
    problems.add('text of the body changed');
  }
  final Set<String> stories = document.storyParts.toSet();
  // saving adds paragraph ids to the parts with text; the body is compared below
  problems.addAll(woComparePackages(before, after, changedXml: stories)
      .where((String line) => !stories.any((String part) => line.startsWith('$part: XML differs'))));
  final List<String> a = _bodyBlocks(before.bytesOf(document.mainPart)!);
  final List<String> b = _bodyBlocks(after.bytesOf(document.mainPart)!);
  // the unedited blocks, by content: the model and the XML need not count alike
  final List<String> kept = <String>[for (final String block in b) if (!block.contains(roundTripMarker)) block];
  if (a.length != b.length) {
    problems.add('blocks of the body: ${a.length} before, ${b.length} after');
  } else if (b.length - kept.length > edited.length) {
    problems.add('more blocks changed than edited');
  } else {
    for (int i = 0; i < a.length; i++) {
      if (!b[i].contains(roundTripMarker) && a[i] != b[i]) {
        problems.add('block $i of the body changed without being edited');
      }
    }
  }
  while (history.canUndo) {
    history.undo();
  }
  if (document.text != text) {
    problems.add('undo does not bring the text back');
  }
  return (saved: saved, problems: problems);
}

// The blocks of the body as XML, without paragraph ids.
List<String> _bodyBlocks(Uint8List part) {
  final XmlElement body = XmlDocument.parse(utf8.decode(part)).rootElement.getElement('body', namespaceUri: _w)!;
  return <String>[
    for (final XmlElement block in body.childElements) _withoutIds(block),
  ];
}

String _withoutIds(XmlElement element) {
  for (final XmlElement e in <XmlElement>[element, ...element.descendantElements]) {
    e.attributes.removeWhere(
        (XmlAttribute a) => a.name.namespaceUri == _w14 && (a.name.local == 'paraId' || a.name.local == 'textId'));
  }
  return element.toXmlString();
}
