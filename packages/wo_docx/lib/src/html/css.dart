// The little CSS that formatted text on the clipboard needs: `style`
// attributes and style sheets with simple selectors.

part of '../../wo_docx.dart';

// The declarations in [text]: names in lower case, the last one counts.
Map<String, String> _cssDeclarations(String text) {
  final Map<String, String> result = <String, String>{};
  // semicolons in quotes or brackets (url(data:…;…)) end nothing
  for (final Match m in RegExp('(?:"[^"]*"|\'[^\']*\'|\\([^)]*\\)|[^;"\'(])+').allMatches(text)) {
    final String part = m.group(0)!;
    final int colon = part.indexOf(':');
    if (colon <= 0) continue;
    final String name = part.substring(0, colon).trim().toLowerCase();
    final String value = part.substring(colon + 1).replaceFirst(RegExp(r'!\s*important\s*$', caseSensitive: false), '').trim();
    if (value.isEmpty) continue;
    result
      ..remove(name) // the order counts (font after font-size)
      ..[name] = value;
  }
  return result;
}

// The rules of style sheets with the selectors `tag`, `.class` and
// `tag.class`, which is all that word processors write; rules with others
// are left out.
class _StyleSheet {
  final Map<String, Map<String, String>> _rules = <String, Map<String, String>>{};

  static final RegExp _simple = RegExp(r'^[a-zA-Z][\w-]*$|^[a-zA-Z]?[\w-]*\.[\w-]+$');

  void add(String css) {
    final String text = css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '').replaceAll('<!--', '').replaceAll('-->', '');
    int at = 0;
    while (at < text.length) {
      final int open = text.indexOf('{', at);
      if (open < 0) return;
      String selectors = text.substring(at, open).trim();
      // the end of the block; the blocks of @media are nested
      int depth = 1;
      int end = open + 1;
      while (end < text.length && depth > 0) {
        final int c = text.codeUnitAt(end++);
        if (c == 0x7B) depth++;
        if (c == 0x7D) depth--;
      }
      at = end;
      // @import and @charset have no block
      if (selectors.startsWith('@')) {
        final int semicolon = selectors.lastIndexOf(';');
        if (semicolon < 0) continue;
        selectors = selectors.substring(semicolon + 1).trim();
        if (selectors.startsWith('@')) continue;
      }
      final Map<String, String> declarations = _cssDeclarations(text.substring(open + 1, max(open + 1, end - 1)));
      if (declarations.isEmpty) continue;
      for (final String selector in selectors.split(',')) {
        final String s = selector.trim();
        if (!_simple.hasMatch(s)) continue;
        final int dot = s.indexOf('.');
        final String key = dot < 0 ? s.toLowerCase() : '${s.substring(0, dot).toLowerCase()}${s.substring(dot)}';
        (_rules[key] ??= <String, String>{}).addAll(declarations);
      }
    }
  }

  // The declarations for an element, its `style` attribute last.
  Map<String, String> of(String tag, Iterable<String> classes, String? style) => <String, String>{
        ...?_rules[tag],
        for (final String c in classes) ...?_rules['.$c'],
        for (final String c in classes) ...?_rules['$tag.$c'],
        if (style != null) ..._cssDeclarations(style),
      };
}

// A colour as `RRGGBB`; '' for transparent, null if not known (inherit,
// auto, …).
String? _cssColour(String? value) {
  if (value == null) return null;
  final String v = value.trim().toLowerCase();
  if (v == 'transparent') return '';
  final Match? hex = RegExp(r'^#([0-9a-f]{3,8})$').firstMatch(v);
  if (hex != null) {
    final String h = hex.group(1)!;
    return switch (h.length) {
      3 || 4 => <String>[for (int i = 0; i < 3; i++) h[i] * 2].join().toUpperCase(),
      6 || 8 => h.substring(0, 6).toUpperCase(),
      _ => null,
    };
  }
  final Match? rgb = RegExp(r'^rgba?\(([^)]*)\)$').firstMatch(v);
  if (rgb != null) {
    final List<String> parts = rgb.group(1)!.split(RegExp(r'[\s,/]+')).where((String s) => s.isNotEmpty).toList();
    if (parts.length < 3) return null;
    if (parts.length > 3 && _cssPart(parts[3], 1) == 0) return '';
    final StringBuffer out = StringBuffer();
    for (final String part in parts.take(3)) {
      final double? c = _cssPart(part, 255);
      if (c == null) return null;
      out.write(c.round().clamp(0, 255).toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    return out.toString();
  }
  return _cssColours[v];
}

// A number, or a percentage of [whole].
double? _cssPart(String text, double whole) {
  final bool percent = text.endsWith('%');
  final double? value = double.tryParse(percent ? text.substring(0, text.length - 1) : text);
  if (value == null || !value.isFinite) return null;
  return percent ? value * whole / 100 : value;
}

const Map<String, String> _cssColours = <String, String>{
  'black': '000000', 'silver': 'C0C0C0', 'gray': '808080', 'grey': '808080', 'white': 'FFFFFF', 'maroon': '800000', //
  'red': 'FF0000', 'purple': '800080', 'fuchsia': 'FF00FF', 'magenta': 'FF00FF', 'green': '008000', 'lime': '00FF00',
  'olive': '808000', 'yellow': 'FFFF00', 'navy': '000080', 'blue': '0000FF', 'teal': '008080', 'aqua': '00FFFF',
  'cyan': '00FFFF', 'orange': 'FFA500', 'brown': 'A52A2A', 'pink': 'FFC0CB', 'gold': 'FFD700', 'violet': 'EE82EE',
  'indigo': '4B0082', 'crimson': 'DC143C', 'coral': 'FF7F50', 'tomato': 'FF6347', 'salmon': 'FA8072', 'tan': 'D2B48C',
  'darkblue': '00008B', 'darkgreen': '006400', 'darkred': '8B0000', 'darkgray': 'A9A9A9', 'darkgrey': 'A9A9A9',
  'darkcyan': '008B8B', 'darkmagenta': '8B008B', 'darkorange': 'FF8C00', 'lightgray': 'D3D3D3', 'lightgrey': 'D3D3D3',
  'lightblue': 'ADD8E6', 'lightgreen': '90EE90', 'lightyellow': 'FFFFE0', 'steelblue': '4682B4', 'royalblue': '4169E1',
  'dimgray': '696969', 'whitesmoke': 'F5F5F5', 'windowtext': '000000', 'window': 'FFFFFF',
};
