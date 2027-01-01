/// Document model of wxoffice and lossless reading and writing of .docx files.
///
/// Pure Dart without UI. Unknown content of a document is kept untouched;
/// saving changes only edited `w:t`, `w:rPr` and `w:pPr` nodes, and the
/// runs and paragraphs that edits ([WoDocument.apply] with a [WoEdit])
/// insert, split, merge or remove.
///
/// ```dart
/// final WoDocxPackage package = WoDocxPackage.read(bytes);
/// final XmlDocument document = package.xmlOf(package.mainDocumentPart);
/// // ... change the tree ...
/// package.markXmlChanged(package.mainDocumentPart);
/// final Uint8List saved = package.save();
/// if (!woIsValidParaId(id)) { ... }
/// ```
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:xml/xml.dart';

import 'src/html/html_loader.dart';

part 'src/compare.dart';
part 'src/content_types.dart';
part 'src/html/css.dart';
part 'src/html/html_read.dart';
part 'src/html/html_write.dart';
part 'src/model/blank_parts.dart';
part 'src/model/blocks.dart';
part 'src/model/caption.dart';
part 'src/model/comment.dart';
part 'src/model/document.dart';
part 'src/model/edit.dart';
part 'src/model/history.dart';
part 'src/model/floating.dart';
part 'src/model/floating_edit.dart';
part 'src/model/format.dart';
part 'src/model/format_edit.dart';
part 'src/model/page_setup_edit.dart';
part 'src/model/paragraph_edit.dart';
part 'src/model/header_footer.dart';
part 'src/model/header_footer_edit.dart';
part 'src/model/note_edit.dart';
part 'src/model/notes.dart';
part 'src/model/numbering.dart';
part 'src/model/link.dart';
part 'src/model/list_edit.dart';
part 'src/model/revision.dart';
part 'src/model/revision_edit.dart';
part 'src/model/revision_record.dart';
part 'src/model/search.dart';
part 'src/model/style_edit.dart';
part 'src/model/table_edit.dart';
part 'src/model/table_format.dart';
part 'src/model/table_grid.dart';
part 'src/model/table_style.dart';
part 'src/model/toc.dart';
part 'src/model/toc_edit.dart';
part 'src/model/fragment.dart';
part 'src/model/para_ids.dart';
part 'src/model/paragraph.dart';
part 'src/model/picture.dart';
part 'src/model/picture_edit.dart';
part 'src/model/svg_image.dart';
part 'src/model/properties.dart';
part 'src/model/shape.dart';
part 'src/model/shape_geometry.dart';
part 'src/model/text_box.dart';
part 'src/model/wml.dart';
part 'src/package.dart';
part 'src/para_id.dart';
part 'src/relationships.dart';
part 'src/xml_part.dart';
