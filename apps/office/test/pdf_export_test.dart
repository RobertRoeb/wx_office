// The PDF export of the writer. Needs the Flutter port:
//   dart tool/port.dart flutter && flutter test
// With PDF_OUT=/some/folder the PDFs are saved there; with
// PDF_IN=/some/folder the .docx files there are exported instead of the
// corpus.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

List<WoPage> layout(String file) => woLayoutDocument(WoDocument.read(File(file).readAsBytesSync())).pages;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<File> corpus = Directory(Platform.environment['PDF_IN'] ?? '../../test/corpus')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.docx'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  test('exports every document of the corpus', () async {
    expect(corpus, isNotEmpty);
    for (final File file in corpus) {
      final List<WoPage> pages = layout(file.path);
      final List<int> progress = <int>[];
      final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
      expect(await woExportPdf(pages, output, title: 'Test', onProgress: (WxPDFProgress p) => progress.add(p.page)),
          isTrue);
      expect(progress, <int>[for (int i = 1; i <= pages.length; i++) i]);
      final Uint8List pdf = await output.result;
      final String s = latin1.decode(pdf);
      expect(RegExp(r'/Type /Page ').allMatches(s).length, pages.length, reason: file.path);
      // everything is embedded, nothing in a font of the viewer
      expect(s, isNot(contains('/Type1')), reason: file.path);
      final String? out = Platform.environment['PDF_OUT'];
      if (out != null) File('$out/${file.uri.pathSegments.last}.pdf').writeAsBytesSync(pdf);
    }
  });

  test('shapes stay shapes, and the text in them is text', () async {
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    expect(await woExportPdf(layout('../../test/corpus/word/shapes.docx'), output), isTrue);
    final String s = latin1.decode(await output.result);
    expect(s, isNot(contains('/Subtype /Image')));
    // the bold font is used only in a text box
    expect(s, contains('Bold'));
  });

  test('can be cancelled', () async {
    final List<WoPage> pages = layout('../../test/corpus/Doc_03.docx');
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    expect(await woExportPdf(pages, output, isCancelled: () => true), isFalse);
    expect(latin1.decode(await output.result), startsWith('%PDF'));
  });
}
