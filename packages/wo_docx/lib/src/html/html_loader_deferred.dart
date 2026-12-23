// The HTML parser loaded when it is needed, see html_loader.dart.

import 'package:html/dom.dart';
import 'package:html/parser.dart' deferred as parser;

/// Parses [html].
Future<Document> parseHtml(String html) async {
  await parser.loadLibrary();
  return parser.parse(html);
}
