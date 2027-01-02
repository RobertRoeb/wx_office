// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Font files and hyphenation patterns that come with the app (lib/assets),
// loaded when a document needs them.

import 'dart:async';
import 'dart:typed_data';

import 'package:wo_hyphen/wo_hyphen.dart';
import 'package:wx_dart/wx_dart.dart';

/// The bundled fonts (`lib/assets/fonts`) and hyphenation patterns
/// (`lib/assets/hyphen`, a copy of `packages/wo_hyphen/data`).
///
/// Nothing is loaded at start: a document asks for what it needs, and
/// every file is loaded once for the whole app. In wxDart Web this is a
/// download, so a document shows with the fallback font and without
/// hyphenation for a moment and is then drawn (and, for hyphenation, laid
/// out) again.
///
/// ```dart
/// final String? file = WxBundledResources.fontFile('Carlito', bold: true);
/// if (file != null) await WxBundledResources.loadFont(file);
/// ```
class WxBundledResources {
  WxBundledResources._();

  // Families with bundled files, and the start of their file names.
  static const Map<String, String> _fontFiles = <String, String>{
    'liberation sans': 'LiberationSans',
    'liberation serif': 'LiberationSerif',
    'liberation mono': 'LiberationMono',
    'carlito': 'Carlito',
    'caladea': 'Caladea',
  };

  // For characters that none of them has, see `woFallbackMetrics` in wo_fonts.
  static const String _symbols = 'dejavu sans';

  // Font files that can be used.
  static final Set<String> _loadedFonts = <String>{};

  /// The bundled file (relative to the assets) of [family] in the given
  /// style, e.g. `fonts/Carlito-BoldItalic.ttf`, or null if the app has no
  /// file for that family. [family] is the family of the metrics the layout
  /// used ([WoFontMetrics.family]), not the font named in the document.
  static String? fontFile(String family, {bool bold = false, bool italic = false}) {
    // no italic style
    if (family.toLowerCase() == _symbols) return bold ? 'fonts/DejaVuSans-Bold.ttf' : 'fonts/DejaVuSans.ttf';
    final String? name = _fontFiles[family.toLowerCase()];
    if (name == null) return null;
    final String style = bold
        ? (italic ? 'BoldItalic' : 'Bold')
        : (italic ? 'Italic' : 'Regular');
    return 'fonts/$name-$style.ttf';
  }

  /// True if [file] (from [fontFile]) has been loaded.
  static bool isFontLoaded(String file) => _loadedFonts.contains(file);

  /// Loads [file] (from [fontFile]) unless it was loaded before; completes
  /// with true when it can be used.
  static Future<bool> loadFont(String file) async {
    if (_loadedFonts.contains(file)) return true;
    final bool ok = await WxFont.loadPrivateFont(file);
    if (ok) _loadedFonts.add(file);
    return ok;
  }

  // Fonts read for embedding, by file.
  static final Map<String, Future<WxPDFTrueTypeFont>> _pdfFonts = <String, Future<WxPDFTrueTypeFont>>{};

  /// Reads [file] (from [fontFile]) to embed it into a PDF. Completes with
  /// an error (a [WxPDFFontException] or [TimeoutException]) if it cannot
  /// be read; the next call tries again.
  static Future<WxPDFTrueTypeFont> pdfFont(String file) {
    final Future<WxPDFTrueTypeFont>? known = _pdfFonts[file];
    if (known != null) return known;
    final Completer<Uint8List> bytes = Completer<Uint8List>();
    final int slash = file.lastIndexOf('/');
    // wxDart logs an error and does not call back if the file is missing
    wxLoadBytesFromResource(file.substring(slash + 1), bytes.complete, subdir: file.substring(0, slash));
    final Future<WxPDFTrueTypeFont> font =
        bytes.future.timeout(const Duration(seconds: 30)).then(WxPDFTrueTypeFont.parse);
    _pdfFonts[file] = font;
    font.then((_) {}, onError: (Object _) {
      _pdfFonts.remove(file);
    });
    return font;
  }

  // Parsed patterns by pattern id; null if the file could not be read.
  static final Map<String, WoHyphenator?> _hyphenators = <String, WoHyphenator?>{};
  // Pattern files being loaded, and who waits for them.
  static final Map<String, List<void Function()>> _waiting = <String, List<void Function()>>{};

  /// The hyphenator for [language] (a tag as in `w:lang`, e.g. `de-DE`), or
  /// null if there are no patterns for it or they are not loaded yet. In
  /// the latter case the patterns are loaded, and [onLoaded] is called when
  /// they have arrived (not if they arrive before this returns, as in
  /// wxDart Native).
  static WoHyphenator? hyphenatorFor(String language, void Function() onLoaded) {
    final String? id = woHyphenationPatternsFor(language);
    if (id == null) return null;
    if (_hyphenators.containsKey(id)) return _hyphenators[id];
    final List<void Function()>? waiting = _waiting[id];
    if (waiting != null) {
      waiting.add(onLoaded);
      return null;
    }
    _waiting[id] = <void Function()>[onLoaded];
    bool returned = false;
    wxLoadStringFromResource('hyph-$id.woh', (String text) {
      WoHyphenator? hyphenator;
      try {
        hyphenator = WoHyphenator.parse(text);
      } on WoHyphenationException catch (e) {
        wxLogError('hyph-$id.woh: ${e.message}');
      }
      _hyphenators[id] = hyphenator;
      final List<void Function()> callbacks = _waiting.remove(id) ?? <void Function()>[];
      if (returned) {
        for (final void Function() callback in callbacks) {
          callback();
        }
      }
    }, subdir: 'hyphen');
    returned = true;
    return _hyphenators[id];
  }
}
