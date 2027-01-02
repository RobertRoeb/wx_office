// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Hands a file over to a new browser tab. A tab cannot be given a file when
// it is opened: it starts with a random key in its address (`file=<key>`)
// and asks for the file on a BroadcastChannel named after the key. The file
// stays in the browser.

import 'dart:async';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:wx_dart/wx_dart.dart';

@JS('window.open')
external JSObject? _openWindow(String url, String target);

@JS('history.replaceState')
external void _replaceState(JSAny? state, String title, String url);

@JS('BroadcastChannel')
extension type _Channel._(JSObject _) implements JSObject {
  external _Channel(String name);
  external void postMessage(JSAny? message);
  external void close();
  external set onmessage(JSFunction handler);
}

extension type _Event._(JSObject _) implements JSObject {
  external _Message get data;
}

// `name` and `data` only in the message with the file.
extension type _Message._(JSObject _) implements JSObject {
  external factory _Message({String kind, String name, JSUint8Array data});
  external String get kind;
  external String get name;
  external JSUint8Array get data;
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external _Blob(JSArray<JSUint8Array> parts);
}

@JS('URL.createObjectURL')
external String _createObjectURL(_Blob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectURL(String url);

@JS('document.createElement')
external _Anchor _createElement(String tag);

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

// wxDownloadFile() exists only in wxDart Web, this also works in wxDart
// Flutter in a browser.
void _download(String name, Uint8List data) {
  final String url = _createObjectURL(_Blob(<JSUint8Array>[data.toJS].toJS));
  _createElement('a')
    ..href = url
    ..download = name
    ..click();
  Timer(const Duration(minutes: 1), () => _revokeObjectURL(url));
}

const String _query = 'file';
const String _asks = 'ask';
const String _gives = 'file';

_Channel _channelFor(String key) => _Channel('wxoffice-file-$key');

/// Opens [file] in a new browser tab with another instance of wxoffice.
/// Call it at once after the click or drop: a browser allows a new tab only
/// then. Returns false if it was blocked: then the file is still to be opened
/// here.
///
/// ```dart
/// if (!await woOpenFileInNewTab(file)) openHere(file);
/// ```
Future<bool> woOpenFileInNewTab(WxFileStoreFile file) async {
  final Random random = Random.secure();
  final String key = <String>[for (int i = 0; i < 4; i++) random.nextInt(0x100000000).toRadixString(16)].join('-');
  final Future<Uint8List> data = file.read()..ignore();
  final _Channel channel = _channelFor(key);
  void onMessage(_Event event) {
    if (event.data.kind != _asks) return;
    data.then((Uint8List bytes) {
      channel.postMessage(_Message(kind: _gives, name: file.name, data: bytes.toJS));
      channel.close();
    }).ignore();
  }

  channel.onmessage = onMessage.toJS;
  if (_openWindow(Uri.base.replace(queryParameters: <String, String>{_query: key}).toString(), '_blank') == null) {
    channel.close();
    return false;
  }
  return true;
}

final String? _key = Uri.base.queryParameters[_query];

/// Whether this browser tab was opened by [woOpenFileInNewTab].
bool get woTabExpectsFile => _key != null;

/// The file this browser tab was opened for; null if there is none or it
/// does not arrive (the tab that has it was closed).
Future<WxFileStoreFile?> woFileForThisTab() async {
  final String? key = _key;
  if (key == null) return null;
  // the file is given once: a reload shows the start page
  _replaceState(null, '', Uri.base.replace(queryParameters: <String, String>{}).toString());
  final Completer<WxFileStoreFile?> received = Completer<WxFileStoreFile?>();
  final _Channel channel = _channelFor(key);
  void onMessage(_Event event) {
    final _Message message = event.data;
    if (message.kind != _gives || received.isCompleted) return;
    received.complete(WxFileStoreFile(_TabFileStore(message.name, message.data.toDart), '/${message.name}'));
  }

  channel.onmessage = onMessage.toJS;
  channel.postMessage(_Message(kind: _asks));
  final WxFileStoreFile? file =
      await received.future.timeout(const Duration(seconds: 10), onTimeout: () => null);
  channel.close();
  return file;
}

// The store of a file from another tab: as for a dropped file, writing
// offers a download.
class _TabFileStore extends WxFileStore {
  _TabFileStore(this._name, this._data);

  final String _name;
  final Uint8List _data;

  @override
  String getName() => 'This device';

  @override
  bool isAvailable() => true;

  @override
  Future<List<WxFileStoreEntry>> list(String folder) async =>
      <WxFileStoreEntry>[WxFileStoreEntry(name: _name, path: '/$_name', size: _data.length)];

  @override
  Future<Uint8List> read(String path) async => _data;

  @override
  Future<void> write(String path, Uint8List data) async => _download(wxFileStoreBaseName(path), data);

  @override
  Future<void> createFolder(String path) => throw UnsupportedError('no folders in a download');

  @override
  Future<void> delete(String path) => throw UnsupportedError('a download cannot be deleted');
}
