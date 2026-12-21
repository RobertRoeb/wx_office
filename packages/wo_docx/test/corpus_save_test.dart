// Typing in the corpus files and saving: only the edited paragraphs change.

@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';

// marks the edited paragraphs; not in any corpus file
const String marker = '\u24e6';

List<File> corpus() => <File>[
      for (final FileSystemEntity e in Directory('../../test/corpus').listSync(recursive: true))
        if (e is File && e.path.endsWith('.docx')) e,
    ]..sort((File a, File b) => a.path.compareTo(b.path));

Map<String, List<int>> unzip(Uint8List bytes) => <String, List<int>>{
      for (final ArchiveFile f in ZipDecoder().decodeBytes(bytes))
        if (f.isFile) f.name: f.content,
    };

XmlElement root(List<int> bytes) => XmlDocument.parse(utf8.decode(bytes)).rootElement;

// the paragraph ids that saving gives to paragraphs without one are no change
String withoutIds(XmlElement element) {
  final XmlElement copy = element.copy();
  for (final XmlElement e in <XmlElement>[copy, ...copy.descendantElements]) {
    e.attributes.removeWhere((XmlAttribute a) => a.name.namespaceUri == _w14 && (a.name.local == 'paraId' || a.name.local == 'textId'));
  }
  return copy.toXmlString();
}

Set<String> paraIds(XmlElement element) => <String>{
      for (final XmlElement e in <XmlElement>[element, ...element.descendantElements])
        if (e.getAttribute('paraId', namespaceUri: _w14) case final String id) id,
    };

List<XmlElement> bodyChildren(XmlElement document) =>
    document.getElement('body', namespaceUri: _w)!.childElements.toList();

void main() {
  final String? out = Platform.environment['WO_SAVE_TEST_OUT'];
  for (final File file in corpus()) {
    test('typing in ${file.path.split('/').last} changes only the edited paragraphs', () {
      final Uint8List bytes = file.readAsBytesSync();
      final WoDocument d = WoDocument.read(bytes, random: Random(3));
      final WoHistory history = WoHistory(d);
      final List<WoBlock> blocks = d.body.blocks;
      final Set<int> edited = <int>{};
      final List<String> expected = <String>[];
      int count = 0;
      for (int i = 0; i < blocks.length; i++) {
        final WoBlock block = blocks[i];
        if (block is! WoParagraph) {
          continue;
        }
        final String text = block.text;
        // only before surrogate pairs and away from the paragraph mark
        final int at = text.length ~/ 3;
        if (at > 0 && text.codeUnitAt(at) >= 0xDC00 && text.codeUnitAt(at) <= 0xDFFF) {
          continue;
        }
        if (count++ % 3 != 0) {
          continue;
        }
        edited.add(i);
        // typed character by character, as the view does
        WoParagraph p = block;
        int offset = at;
        for (final String c in <String>[marker, 'a', 'b', marker]) {
          final WoChange change = history.apply(WoInsertText(p, offset, c), label: 'Typing');
          p = change.caret.paragraph;
          offset = change.caret.offset;
        }
        if (edited.length.isEven) {
          // and a paragraph split between the markers
          history.apply(WoSplitParagraph(p, at + 2), label: 'Split');
        }
        expected.add(text);
      }
      expect(edited, isNotEmpty);
      final Uint8List saved = d.save();
      if (out != null) {
        File('$out/${file.path.split('/').last.replaceAll('.docx', '.typed.docx')}').writeAsBytesSync(saved);
      }

      final Map<String, List<int>> before = unzip(bytes);
      final Map<String, List<int>> after = unzip(saved);
      expect(after.keys.toSet(), before.keys.toSet());
      final List<String> stories = d.storyParts;
      for (final String name in before.keys) {
        if (!stories.contains(name)) {
          expect(after[name], before[name], reason: '$name changed');
        } else if (name != d.mainPart) {
          expect(withoutIds(root(after[name]!)), withoutIds(root(before[name]!)), reason: '$name changed');
        }
      }

      // the main part: the root keeps its attributes, every block that was
      // not edited is there unchanged and in order, ids are kept
      final XmlElement rootBefore = root(before[d.mainPart]!);
      final XmlElement rootAfter = root(after[d.mainPart]!);
      for (final XmlAttribute a in rootBefore.attributes) {
        expect(rootAfter.getAttributeNode(a.name.local, namespaceUri: a.name.namespaceUri)?.value, a.value,
            reason: 'attribute ${a.name.qualified} of the root');
      }
      expect(paraIds(rootAfter), containsAll(paraIds(rootBefore)));
      final List<XmlElement> childrenBefore = bodyChildren(rootBefore);
      final List<String> kept = <String>[
        for (int i = 0; i < childrenBefore.length; i++)
          if (!edited.contains(i)) withoutIds(childrenBefore[i]),
      ];
      final List<String> keptAfter = <String>[
        for (final XmlElement e in bodyChildren(rootAfter))
          if (!e.innerText.contains(marker)) withoutIds(e),
      ];
      expect(keptAfter, kept);

      // the edited paragraphs read back with the typed text
      final WoDocument read = WoDocument.read(saved);
      final List<String> typed = <String>[];
      String? first;
      for (final WoBlock block in read.body.blocks) {
        if (block is WoParagraph && block.text.contains(marker)) {
          final String text = block.text;
          if (text.indexOf(marker) == text.lastIndexOf(marker) && first == null) {
            first = text; // the first half of a split paragraph
            continue;
          }
          final String whole = first == null ? text : first + text;
          first = null;
          typed.add(whole.replaceFirst('${marker}ab$marker', ''));
        }
      }
      expect(typed, expected);
    });
  }
}
