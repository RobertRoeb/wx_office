// Tracked changes in the PDF. Needs the Flutter port (see pdf_export_test.dart).

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the PDF shows the changes as the view does', () async {
    final WoDocxPackage package = WoDocument.blank(bare: true).package;
    package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body><w:p><w:pPr><w:rPr><w:del w:id="1" w:author="A"/></w:rPr></w:pPr>'
        '<w:r><w:t>a</w:t></w:r><w:del w:id="2" w:author="A"><w:r><w:rPr><w:rFonts w:ascii="Calibri"/></w:rPr><w:delText>gone</w:delText></w:r></w:del>'
        '</w:p></w:body></w:document>'));
    final WoDocument d = WoDocument.fromPackage(package);
    Future<String> pdf({required bool show}) async {
      final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
      expect(await woExportPdf(woLayoutDocument(d, showRevisions: show).pages, output), isTrue);
      final String? out = Platform.environment['PDF_OUT'];
      if (out != null) File('$out/tracked_$show.pdf').writeAsBytesSync(await output.result);
      return latin1.decode(await output.result);
    }

    // the font that only deleted text uses is embedded, too
    expect(await pdf(show: true), contains('Carlito'));
    expect(await pdf(show: false), isNot(contains('Carlito')));
  });
}
