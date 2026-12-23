// The HTML parser as part of the program, see html_loader.dart.

import 'package:html/dom.dart';
import 'package:html/parser.dart' as parser;

/// Parses [html].
Future<Document> parseHtml(String html) async => parser.parse(html);
