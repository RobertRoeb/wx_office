// Translatable strings.
//
// Every user-visible string of wxoffice goes through woTr(), so that the real
// translation (gettext-like, see ROADMAP.md) can be added later without
// touching the UI code. For now woTr() returns the text unchanged.

/// Translates [text] and fills in its placeholders.
///
/// [text] is the English original and must be a string literal, so that a
/// tool can extract it for translators. [context] tells the translator where
/// the string is used when the text alone is ambiguous, e.g. "Open" as a verb
/// on a button or as an adjective in a status.
///
/// Placeholders are written `{name}` and replaced with the values of [args]
/// after the translation, so that translators can move them:
///
/// ```dart
/// final String title = woTr('Document {number}', args: <String, String>{'number': '1'});
/// final String label = woTr('Open', context: 'File menu');
/// ```
String woTr(String text, {String? context, Map<String, String> args = const <String, String>{}}) {
  // The translation will be looked up here, with [context].
  String result = text;
  for (final MapEntry<String, String> arg in args.entries) {
    result = result.replaceAll('{${arg.key}}', arg.value);
  }
  return result;
}

/// Marks [text] for translation without translating it.
///
/// Use it where a string literal is stored and translated later with
/// [woTr], e.g. the label of a command, which is translated when it is
/// shown (like `N_()` of gettext):
///
/// ```dart
/// final WoSimpleCommand bold = WoSimpleCommand(id: 'format.bold', label: woTrMark('Bold'), ...);
/// button.setLabel(woTr(bold.label));
/// ```
String woTrMark(String text) => text;
