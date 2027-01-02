// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The documents opened or saved last: remembered in the settings, and the
// list of them for the start window and the File pages.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/art.dart';
import 'recovery_place.dart';
import 'settings.dart';
import 'window_gone.dart';

/// A document that was opened or saved.
class WoRecentFile {
  const WoRecentFile._(this.path, this.time, {required this.inBrowser});

  /// Describes [file]; null if it cannot be found again by its path: a file
  /// that the user has given to the browser, or one in a cloud service.
  static WoRecentFile? of(WxFileStoreFile file, {DateTime? time}) {
    final String? local = woLocalPath(file);
    final bool inBrowser = local == null && file.store is WxBrowserFileStore;
    if (local == null && !inBrowser) return null;
    return WoRecentFile._(local ?? file.path, time ?? DateTime.now(), inBrowser: inBrowser);
  }

  /// Reads what [toJson] has written; null if [json] is something else.
  static WoRecentFile? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final Object? path = json['path'];
    final Object? time = json['time'];
    final DateTime? at = time is String ? DateTime.tryParse(time) : null;
    if (path is! String || path.isEmpty || at == null) return null;
    return WoRecentFile._(path, at.toLocal(), inBrowser: json['place'] == 'browser');
  }

  /// The path on this computer, or in the storage of the browser.
  final String path;

  /// When it was opened or saved.
  final DateTime time;

  /// Whether it is in the storage of the browser.
  final bool inBrowser;

  /// For the settings.
  Map<String, Object?> toJson() => <String, Object?>{
        'place': inBrowser ? 'browser' : 'computer',
        'path': path,
        'time': time.toUtc().toIso8601String(),
      };

  int get _nameStart => path.lastIndexOf(RegExp(inBrowser || !wxIsMSW() ? '/' : r'[\\/]')) + 1;

  /// The name without the folder.
  String get name => path.substring(_nameStart);

  /// The folder, for the user.
  String get folder {
    final String folder = path.substring(0, _nameStart > 1 ? _nameStart - 1 : _nameStart);
    return inBrowser ? '${woTr('This browser')}$folder' : folder;
  }

  /// The file itself.
  WxFileStoreFile get file =>
      inBrowser ? WxFileStoreFile(WxBrowserFileStore(), path) : WxLocalFileStore.fileOf(path);

  /// Whether both are the same file.
  bool isSame(WoRecentFile other) =>
      inBrowser == other.inBrowser &&
      (wxIsMSW() && !inBrowser ? path.toLowerCase() == other.path.toLowerCase() : path == other.path);
}

/// The documents opened or saved last, the latest first.
///
/// ```dart
/// unawaited(woRecentFiles.add(file));
/// await woRecentFiles.load();
/// print(woRecentFiles.files.first.name);
/// ```
class WoRecentFiles {
  /// Creates the list that is kept in [settings].
  WoRecentFiles(this.settings);

  /// Where they are remembered.
  final WoSettings settings;

  /// How many are remembered.
  static const int limit = 20;

  static const String _name = 'recentFiles';

  List<WoRecentFile> _files = const <WoRecentFile>[];

  /// What was read last, see [load].
  List<WoRecentFile> get files => _files;

  /// Reads the list again: other instances change it, too.
  Future<void> load() async => _set(await settings.read(_name));

  /// Puts [file] at the top; nothing happens if it could not be found again.
  Future<void> add(WxFileStoreFile file) async {
    final WoRecentFile? recent = WoRecentFile.of(file);
    if (recent == null) return;
    await _change((List<WoRecentFile> old) =>
        <WoRecentFile>[recent, ...old.where((WoRecentFile f) => !f.isSame(recent))].take(limit).toList());
  }

  /// Takes [file] out of the list.
  Future<void> remove(WoRecentFile file) =>
      _change((List<WoRecentFile> old) => old.where((WoRecentFile f) => !f.isSame(file)).toList());

  /// Forgets all.
  Future<void> clear() => _change((_) => const <WoRecentFile>[]);

  Future<void> _change(List<WoRecentFile> Function(List<WoRecentFile> old) change) => settings.update(_name, (Object? old) {
        _set(<Object?>[for (final WoRecentFile f in change(_read(old))) f.toJson()]);
        return <Object?>[for (final WoRecentFile f in _files) f.toJson()];
      });

  static List<WoRecentFile> _read(Object? json) => <WoRecentFile>[
        if (json is List<Object?>)
          for (final Object? one in json) ?WoRecentFile.fromJson(one),
      ];

  void _set(Object? json) {
    _files = List<WoRecentFile>.unmodifiable(_read(json));
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  final List<void Function()> _listeners = <void Function()>[];

  /// Calls [listener] when [files] may have changed.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener added with [addListener].
  void removeListener(void Function() listener) => _listeners.remove(listener);
}

/// The list of this program.
final WoRecentFiles woRecentFiles = WoRecentFiles(woSettings);

/// Calls [open] with the document of [woRecentFiles] at [path]. If it is not
/// there any more, the user is asked over [parent] whether to take it out of
/// the list.
///
/// Looking for the file takes time, in which the user may close [parent].
/// Nothing happens then (see [WoWindowGone]).
Future<void> woOpenRecent(WxTopLevelWindow parent, String path, void Function(WxFileStoreFile file) open) async {
  final WoRecentFile? recent = woRecentFiles.files.where((WoRecentFile f) => f.path == path).firstOrNull;
  if (recent == null) return;
  final WxFileStoreFile file = recent.file;
  bool exists;
  try {
    exists = await file.store.exists(file.path);
  } on Object {
    // the folder has gone
    exists = false;
  }
  if (parent.isBeingDeleted()) return;
  if (exists) {
    open(file);
    return;
  }
  final WxMessageDialog question = WxMessageDialog(
      parent, woTr('{name} was not found.', args: <String, String>{'name': recent.name}),
      caption: 'WxOffice', style: wxYES_NO | wxICON_WARNING);
  question.setExtendedMessage(
      woTr('It was in {folder}. Take it out of the list?', args: <String, String>{'folder': recent.folder}));
  question.setYesNoLabels(woTr('Take out'), woTr('Keep'));
  question.showModal((int ret, Object? _) {
    if (ret == wxID_YES) unawaited(woRecentFiles.remove(recent));
  });
}

/// The page "Open recent" of a backstage: the documents of [woRecentFiles] with
/// one of the extensions, and an entry that forgets all.
///
/// ```dart
/// final WxRecentList recent = WxRecentList(backstage, id, extensions: const <String>['docx'],
///     onChosen: (String path) => commands.executeById('file.open_recent', <String, Object?>{'path': path}));
/// ```
class WxRecentList extends WxRibbonBackstageList {
  /// Creates the page. [onChosen] gets the path of the document clicked, see
  /// [woOpenRecent].
  WxRecentList(super.parent, int id, {required this.extensions, required void Function(String path) onChosen})
      : super(id: id, title: woTr('Recently opened documents')) {
    bindRibbonBackstageListClickedEvent((WxRibbonBackstageEvent event) {
      final int index = event.getIndex();
      if (index < 0 || index >= _paths.length) return;
      final String? path = _paths[index];
      if (path != null) {
        onChosen(path);
      } else if (_paths.length > 1) {
        unawaited(woRecentFiles.clear());
      }
    }, id);
    showFiles();
  }

  /// The extensions of the documents shown, `docx`.
  final List<String> extensions;

  // of the entries; null for the last one, which is none
  List<String?> _paths = const <String?>[];

  /// Shows [WoRecentFiles.files], with icons in the colours of now.
  void showFiles() {
    String two(int n) => '$n'.padLeft(2, '0');
    final List<WoRecentFile> files = <WoRecentFile>[
      for (final WoRecentFile f in woRecentFiles.files)
        if (extensions.any((String e) => f.name.toLowerCase().endsWith('.$e'))) f,
    ];
    _paths = <String?>[for (final WoRecentFile f in files) f.path, null];
    setEntries(<WxRibbonBackstageListEntry>[
      for (final WoRecentFile f in files)
        WxRibbonBackstageListEntry(f.name,
            subtitle: '${f.time.year}-${two(f.time.month)}-${two(f.time.day)}   ${f.folder}',
            icon: wxArtBitmap(_iconOf(f), 32)),
      if (files.isEmpty)
        WxRibbonBackstageListEntry(woTr('No documents yet'))
      else
        WxRibbonBackstageListEntry(woTr('Clear the list'),
            subtitle: woTr('The documents themselves stay'), icon: wxArtBitmap('file.close', 32)),
    ]);
  }

  // (the icon of the writer in the start window has a plus: a new document)
  static String _iconOf(WoRecentFile file) =>
      file.name.toLowerCase().endsWith('.docx') ? 'file.template' : 'paint.image';
}
