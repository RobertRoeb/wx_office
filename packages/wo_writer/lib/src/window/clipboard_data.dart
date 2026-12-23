// Text for the clipboard (later also drag and drop) in the formats of
// wxoffice: formatted (a fragment, see WoFragment) and plain.

import 'dart:convert';
import 'dart:typed_data';

import 'package:wo_docx/wo_docx.dart';
import 'package:wx_dart/wx_dart.dart';

/// The clipboard format of formatted text: [WoFragment.toXml] in UTF-8.
/// Its version is in the XML (the namespace of the fragment).
final WxDataFormat woFragmentFormat = WxDataFormat.fromId('org.wxoffice.fragment');

// The fragment given to [woTextData] last by this program (any window) and
// its bytes: received again, the fragment itself is taken, not a copy read
// from the bytes. It knows its document, so its lists stay when it is
// inserted there.
({Uint8List bytes, WoFragment fragment})? _given;

/// The data for selected text: [fragment], if there is one, for wxoffice (in
/// this and in other windows and programs) and [text] for all others.
WxDataObject woTextData(String text, WoFragment? fragment) {
  final WxDataObjectComposite data = WxDataObjectComposite();
  _given = null;
  if (fragment != null) {
    final Uint8List bytes = utf8.encode(fragment.toXml());
    _given = (bytes: bytes, fragment: fragment);
    data.add(WxCustomDataObject(woFragmentFormat)..setCustomData(bytes), preferred: true);
  }
  data.add(WxTextDataObject(text));
  return data;
}

/// Receives text given with [woTextData] or by another program.
///
/// ```dart
/// final WoTextReceiver received = WoTextReceiver();
/// if (await clipboard.getDataAsync(received.data)) {
///   final WoFragment? fragment = received.fragment;   // null: take received.text
/// }
/// ```
class WoTextReceiver {
  /// Creates a receiver for one paste; [formatted] false takes only plain
  /// text.
  WoTextReceiver({bool formatted = true}) {
    if (formatted) data.add(_custom, preferred: true);
    data.add(_text);
  }

  /// The object to be filled.
  final WxDataObjectComposite data = WxDataObjectComposite();

  final WxCustomDataObject _custom = WxCustomDataObject(woFragmentFormat);
  final WxTextDataObject _text = WxTextDataObject('');

  bool get _isFormatted => data.getReceivedFormat().getId() == woFragmentFormat.getId();

  /// The formatted text, null if plain [text] was received, or if it cannot
  /// be read (see [isReadable]).
  late final WoFragment? fragment = _readFragment();

  WoFragment? _readFragment() {
    if (!_isFormatted) return null;
    final Uint8List bytes = _custom.getCustomData();
    final ({Uint8List bytes, WoFragment fragment})? given = _given;
    if (given != null && _equal(given.bytes, bytes)) return given.fragment;
    try {
      return WoFragment.fromXml(utf8.decode(bytes));
    } on FormatException {
      return null;
    } on WoDocxException {
      return null;
    }
  }

  /// False if formatted text was received that this version cannot read.
  bool get isReadable => !_isFormatted || fragment != null;

  /// The plain text, if that was received.
  String get text => _text.getText();

  static bool _equal(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
