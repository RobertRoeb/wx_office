// Text for the clipboard and drag and drop in the formats of
// wxoffice: formatted (a fragment, see WoFragment), HTML and plain.

import 'dart:async';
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
/// this and in other windows and programs) and as HTML for word processors
/// and browsers, and [text] for all others. [bitmap]: the image, if a picture
/// alone is selected, for graphics programs.
WxDataObject woTextData(String text, WoFragment? fragment, {WxBitmap? bitmap}) {
  final WxDataObjectComposite data = WxDataObjectComposite();
  _given = null;
  if (fragment != null) {
    final Uint8List bytes = utf8.encode(fragment.toXml());
    _given = (bytes: bytes, fragment: fragment);
    data.add(WxCustomDataObject(woFragmentFormat)..setCustomData(bytes), preferred: true);
    data.add(WxHTMLDataObject(fragment.toHtml()));
  }
  if (bitmap != null) data.add(WxBitmapDataObject(bitmap));
  if (text.isNotEmpty || fragment == null) data.add(WxTextDataObject(text));
  return data;
}

/// What a [WoTextReceiver] takes, the best format first.
enum WoTextFormats {
  /// The format of wxoffice, HTML, plain text.
  all,

  /// HTML, plain text.
  standard,

  /// An image.
  picture,

  /// Plain text only.
  plain,

  /// All of them, for a drop target: the format of wxoffice, files, an image,
  /// HTML, plain text. Images come before HTML, which for a picture dragged
  /// from a browser has only its address.
  dropped,
}

// The names of image files on the clipboard, the best one first: their data
// is taken as it is (wxWidgets gives bitmaps only as pixels). In
// browsers, images are always PNG files.
final List<WxDataFormat> _imageFormats = <WxDataFormat>[
  if (wxUsesNative())
    for (final String name in wxIsMac()
        ? const <String>['public.jpeg', 'public.png']
        : wxIsMSW()
            ? const <String>['JFIF', 'PNG']
            : const <String>['image/jpeg'])
      WxDataFormat.fromId(name),
];

// Images Word puts beside the HTML in a temporary folder, the only files that
// are read for HTML: it may come from any web page.
Future<Uint8List?> _wordImage(String url) async {
  if (!wxUsesNative() || !url.startsWith('file:') || !url.toLowerCase().contains('/msohtmlclip')) return null;
  try {
    // Word writes file:////Users/… on the Mac
    final Uri uri = Uri.parse(url.replaceFirst(RegExp('^file:/*'), 'file:///'));
    if (uri.pathSegments.contains('..')) return null;
    return await WxLocalFileStore.fileOf(uri.toFilePath()).read();
  } on Object {
    return null; // not there (any more), or not allowed
  }
}

/// Receives text and pictures given with [woTextData] or by another program.
///
/// ```dart
/// final WoTextReceiver? received = await WoTextReceiver.from(clipboard, WoTextFormats.all);
/// final WoFragment? fragment = received?.fragment;   // null: take received.text
/// ```
class WoTextReceiver {
  /// Takes the best data on the open [clipboard], beginning with [formats];
  /// null if there is nothing that can be used. The clipboard is read
  /// at once, before the first await (see [WxClipboard]).
  static Future<WoTextReceiver?> from(WxClipboard clipboard, WoTextFormats formats) async {
    WoTextFormats? next = formats;
    while (next != null) {
      final WoTextReceiver received = WoTextReceiver(formats: next);
      if (await clipboard.getDataAsync(received.data)) {
        await received.read();
        next = received.otherFormats;
        if (next == null) return received;
      } else {
        next = switch (next) {
          WoTextFormats.all || WoTextFormats.standard => WoTextFormats.picture,
          WoTextFormats.picture => formats == WoTextFormats.picture ? null : WoTextFormats.plain,
          WoTextFormats.plain || WoTextFormats.dropped => null,
        };
      }
    }
    return null;
  }

  /// Creates a receiver for one paste.
  WoTextReceiver({WoTextFormats formats = WoTextFormats.all}) : _formats = formats {
    if (formats == WoTextFormats.all || formats == WoTextFormats.dropped) data.add(_custom, preferred: true);
    if (formats == WoTextFormats.dropped) data.add(_files);
    if (formats == WoTextFormats.picture || formats == WoTextFormats.dropped) {
      for (final WxCustomDataObject file in _imageFiles) {
        data.add(file);
      }
      data.add(_bitmap);
      if (formats == WoTextFormats.picture) return;
    }
    if (formats != WoTextFormats.plain) data.add(_html);
    data.add(_text);
  }

  final WoTextFormats _formats;

  /// The object to be filled.
  final WxDataObjectComposite data = WxDataObjectComposite();

  final WxCustomDataObject _custom = WxCustomDataObject(woFragmentFormat);
  final WxHTMLDataObject _html = WxHTMLDataObject('');
  final WxTextDataObject _text = WxTextDataObject('');
  final WxFileDataObject _files = WxFileDataObject();

  final List<WxCustomDataObject> _imageFiles = <WxCustomDataObject>[
    for (final WxDataFormat format in _imageFormats) WxCustomDataObject(format),
  ];
  late final WxBitmapDataObject _bitmap = WxBitmapDataObject(WxBitmap(1, 1));

  bool get _isHtml => data.getReceivedFormat().getType() == wxDF_HTML;

  bool get _isFiles => data.getReceivedFormat().getType() == wxDF_FILENAME;

  bool get _isPicture {
    final WxDataFormat format = data.getReceivedFormat();
    return format.getType() == wxDF_BITMAP ||
        _imageFormats.any((WxDataFormat image) => image.getId() == format.getId());
  }

  bool get _isFormatted => data.getReceivedFormat().getId() == woFragmentFormat.getId();

  /// The formatted text, null if plain [text] was received, or if it cannot
  /// be read (see [otherFormats]). A picture for [WoTextFormats.picture].
  WoFragment? get fragment => _fragment;
  WoFragment? _fragment;

  /// Reads the formatted text received, for [fragment], and returns it. The
  /// data is taken at once, before the first await.
  Future<WoFragment?> read() async {
    try {
      return _fragment = await _readFragment();
    } on DeferredLoadException {
      _failed = true; // wxDart Web: no connection to load the HTML parser
      return _fragment = null;
    }
  }

  bool _failed = false;

  Future<WoFragment?> _readFragment() async {
    if (_formats == WoTextFormats.picture || _formats == WoTextFormats.dropped && _isPicture) return _readPicture();
    if (_isHtml) return woFragmentFromHtml(_html.getHTML(), loadImage: _wordImage);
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

  Future<WoFragment?> _readPicture() async {
    final String id = data.getReceivedFormat().getId();
    for (int i = 0; i < _imageFiles.length; i++) {
      if (_imageFormats[i].getId() != id) continue;
      final WoImageData? image = WoImageData.read(_imageFiles[i].getCustomData());
      if (image != null) return WoFragment.picture(image);
    }
    if (!wxUsesNative()) {
      final Uint8List? bytes = _bitmap.getData(WxDataFormat(wxDF_BITMAP));
      final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
      if (image != null) return WoFragment.picture(image);
    }
    final WxBitmap? bitmap = _bitmap.getBitmap();
    if (bitmap == null || !await bitmap.waitUntilOk()) return null;
    final WxImage? pixels = await bitmap.convertToImage();
    return pixels == null
        ? null
        : WoFragment.picture(WoImageData.fromPixels(pixels.getWidth(), pixels.getHeight(), pixels.getRGBA()));
  }

  /// The formats to try if the text received could not be read (it is in the
  /// format of another version of wxoffice, or the HTML of a picture that is
  /// not in it); null if it could.
  WoTextFormats? get otherFormats => _failed
      ? WoTextFormats.plain
      : _isFormatted && fragment == null
          ? WoTextFormats.standard
          : _isHtml && fragment == null
              ? WoTextFormats.picture
              : _formats == WoTextFormats.picture && fragment == null
                  ? WoTextFormats.plain
                  : null;

  /// The files, if files were received ([WoTextFormats.dropped]), else empty.
  List<WxFileStoreFile> get files =>
      _formats == WoTextFormats.dropped && _isFiles ? _files.getStoreFiles() : const <WxFileStoreFile>[];

  /// The plain text, if that was received.
  String get text => _formats == WoTextFormats.dropped && (_isFormatted || _isHtml || _isPicture || _isFiles)
      ? ''
      : _text.getText();

  static bool _equal(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
