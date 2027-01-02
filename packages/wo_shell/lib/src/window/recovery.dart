// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Backups of documents with changes that are not saved, and their recovery
// after a crash.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'app_kinds.dart';
import 'recovery_place.dart';
import 'window_model.dart';

/// Keeps a backup of one open document while it has changes that are not
/// saved. After a crash the start page offers it ([woOfferRecovered]).
///
/// It is written when the user pauses, at the latest some seconds after the
/// first change; the more rarely the longer that takes. Once the document is
/// saved, or closed by the user, the backup is deleted. If there is no place
/// for backups, or no space, there is none: nothing is reported.
///
/// ```dart
/// final WoBackup backup = WoBackup(kind: 'writer', name: () => session.name,
///     save: () => session.document.save(), isModified: () => session.isModified);
/// history.addListener(backup.changed);
/// ...
/// backup.end();
/// ```
class WoBackup {
  /// Creates the backup of a document of the program [kind] (`WoAppKind.id`)
  /// called [name], whose file has the bytes [save] returns.
  WoBackup({required this.kind, required this.name, required this.save, required this.isModified});

  /// The program.
  final String kind;

  /// The name shown when the document is recovered.
  final String Function() name;

  /// Makes the bytes of the file.
  final Uint8List Function() save;

  /// Whether the document has changes that are not saved.
  final bool Function() isModified;

  /// How long the user pauses before a backup is written, and how long one
  /// is put off at most (changed by tests).
  static Duration pause = const Duration(seconds: 2);
  static Duration longest = const Duration(seconds: 15);

  final String _id = _newId();
  Timer? _timer;
  // the first change that is not in the backup
  DateTime? _since;
  // no backup before: making one may take at most a twentieth of the time
  DateTime _notBefore = DateTime(0);
  bool _exists = false;
  bool _ended = false;

  /// To be called after every change of the document, and when it is saved.
  void changed() {
    if (_ended) return;
    if (!isModified()) {
      _drop();
      return;
    }
    final DateTime now = DateTime.now();
    final DateTime latest = (_since ??= now).add(longest);
    DateTime at = now.add(pause);
    if (at.isAfter(latest)) at = latest;
    if (at.isBefore(_notBefore)) at = _notBefore;
    _timer?.cancel();
    _timer = Timer(at.isAfter(now) ? at.difference(now) : Duration.zero, () => unawaited(write()));
  }

  /// Writes the backup now; completes with whether it is written.
  Future<bool> write() async {
    _timer?.cancel();
    _timer = null;
    _since = null;
    if (_ended || !isModified()) return false;
    final Stopwatch watch = Stopwatch()..start();
    final Uint8List data;
    try {
      data = save();
    } on Object {
      return false; // saving will tell the user
    }
    _notBefore = DateTime.now().add(watch.elapsed * 20);
    final String about = jsonEncode(<String, String>{
      'kind': kind,
      'name': name(),
      'time': DateTime.now().toUtc().toIso8601String(),
    });
    _exists = true;
    return _inOrder(() async {
      final WxFileStore? store = _store;
      if (store == null) return false;
      await (_held ??= woHoldInstance(_instance));
      await store.write('$_ownFolder/$_id$_aboutEnd', utf8.encode(about));
      await store.write('$_ownFolder/$_id$_dataEnd', data);
      return true;
    });
  }

  /// The document was opened from [document], whose backup goes once there is
  /// one of this document.
  Future<void> takeOver(WoRecovered document) async {
    if (await write()) await document.delete();
  }

  void _drop() {
    _timer?.cancel();
    _timer = null;
    _since = null;
    if (!_exists) return;
    _exists = false;
    unawaited(_inOrder(() => _delete(_ownFolder, _id)));
  }

  /// The document is closed: no more backups. The one there is is deleted,
  /// or with [keep] left (the session ends without a question to the user).
  void end({bool keep = false}) {
    if (_ended) return;
    if (!keep) _drop();
    _timer?.cancel();
    _ended = true;
  }
}

/// A document of an instance of wxoffice that ended without saving it.
class WoRecovered {
  WoRecovered._(this._folder, this._id, this.kind, this.name, this.time);

  final String _folder;
  final String _id;

  /// The program (`WoAppKind.id`), the name of the document, and when the
  /// backup was written.
  final String kind;
  final String name;
  final DateTime time;

  /// The name of the document opened from it: "Report (recovered).docx". It
  /// does not take the place of the original file until the user saves it so.
  String get newName {
    final String mark = ' (${woTr('recovered')})';
    if (name.contains(mark)) return name;
    final int dot = name.lastIndexOf('.');
    return dot <= 0 ? '$name$mark' : '${name.substring(0, dot)}$mark${name.substring(dot)}';
  }

  /// The bytes of the file.
  Future<Uint8List> read() => _store!.read('$_folder/$_id$_dataEnd');

  /// Deletes the backup: once the document is open with a backup of its own,
  /// or if the user does not want it.
  Future<void> delete() => _inOrder(() => _delete(_folder, _id));

  /// The documents that can be recovered, the newest first. (Those of other
  /// instances that still run are not among them.)
  static Future<List<WoRecovered>> find() async {
    final List<WoRecovered> result = <WoRecovered>[];
    final WxFileStore? store = _store;
    if (store == null) return result;
    final List<WxFileStoreEntry> instances;
    try {
      instances = await store.list(woRecoveryFolder);
    } on Object {
      return result; // no backup was ever written
    }
    for (final WxFileStoreEntry instance in instances) {
      if (!instance.isFolder || instance.name == _instance) continue;
      try {
        if (await woInstanceRuns(instance.name)) continue;
        final Set<String> files = <String>{for (final WxFileStoreEntry e in await store.list(instance.path)) e.name};
        bool found = false;
        for (final String file in files) {
          if (!file.endsWith(_dataEnd)) continue;
          final String id = file.substring(0, file.length - _dataEnd.length);
          if (!files.contains('$id$_aboutEnd')) continue;
          final Object? about = jsonDecode(utf8.decode(await store.read('${instance.path}/$id$_aboutEnd')));
          if (about case {'kind': final String kind, 'name': final String name, 'time': final String time}) {
            result.add(WoRecovered._(instance.path, id, kind, name, DateTime.parse(time).toLocal()));
            found = true;
          }
        }
        if (!found) await store.delete(instance.path);
      } on Object {
        continue; // gone in between, or damaged
      }
    }
    return result..sort((WoRecovered a, WoRecovered b) => b.time.compareTo(a.time));
  }
}

// the user does not want to be asked again in this run
bool _later = false;
bool _asking = false;

/// Looks for documents to recover and asks the user which to open; [parent]
/// is the window shown. To be called when wxoffice has started and when the
/// start page is shown. [open] opens a document (by default as the program
/// does it, `WoAppKind.openRecovered`).
Future<void> woOfferRecovered(WxWindow parent, {Future<void> Function(WoRecovered document)? open}) async {
  if (_later || _asking) return;
  _asking = true;
  final List<WoRecovered> all;
  try {
    all = <WoRecovered>[
      for (final WoRecovered r in await WoRecovered.find())
        if (woAppKind(r.kind)?.openRecovered != null) r,
    ];
  } on Object {
    _asking = false;
    return;
  }
  if (all.isEmpty) {
    _asking = false;
    return;
  }
  _showRecovered(parent, all, open ?? (WoRecovered r) => woAppKind(r.kind)!.openRecovered!(r));
}

void _showRecovered(WxWindow parent, List<WoRecovered> all, Future<void> Function(WoRecovered document) open) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Recover documents'));
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.add(WxStaticText(dialog, -1, woTr('WxOffice ended without saving these documents:')),
      flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
  String two(int n) => '$n'.padLeft(2, '0');
  final WxListBox list = WxListBox(dialog, -1, size: const WxSize(420, 140), choices: <String>[
    for (final WoRecovered r in all)
      '${r.name}   (${r.time.year}-${two(r.time.month)}-${two(r.time.day)} ${two(r.time.hour)}:${two(r.time.minute)})',
  ]);
  list.setSelection(0);
  sizer.add(list, proportion: 1, flag: wxEXPAND | wxALL, border: 16);
  final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
  const int openId = 5970;
  const int deleteId = 5971;
  const int laterId = 5972;
  const int deleteAllId = 5973;
  void button(int id, String label) {
    final WxButton button = WxButton(dialog, id, label);
    button.bindButtonEvent((_) => dialog.endModal(id), id);
    row.add(button, flag: wxLEFT, border: 8);
  }

  button(deleteId, woTr('Delete'));
  if (all.length > 1) button(deleteAllId, woTr('Delete all ...'));
  button(laterId, woTr('Later'));
  button(openId, woTr('Open'));
  sizer.addSizer(row, flag: wxALIGN_RIGHT | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  dialog.showModal((int ret, Object? _) {
    final int index = list.getSelection();
    dialog.destroy();
    if (ret == deleteAllId) {
      Timer.run(() => _confirmDeleteAll(parent, all, open));
      return;
    }
    if ((ret != openId && ret != deleteId) || index < 0 || index >= all.length) {
      _later = true;
      _asking = false;
      return;
    }
    // from a timer: see `_chooseFileToSave` in wo_writer
    Timer.run(() => unawaited(ret == openId ? _open(parent, all[index], open) : _confirmDelete(parent, all, index, open)));
  });
}

Future<void> _open(WxWindow parent, WoRecovered document, Future<void> Function(WoRecovered document) open) async {
  bool opened = false;
  try {
    await open(document);
    opened = true;
  } on Object catch (e) {
    // it stays, for another attempt
    _later = true;
    final WxMessageDialog error = WxMessageDialog(
        parent, woTr('{name} could not be opened.', args: <String, String>{'name': document.name}),
        caption: 'WxOffice', style: wxOK | wxICON_ERROR);
    error.setExtendedMessage('$e');
    error.showModal((int ret, Object? _) {});
  }
  _asking = false;
  // the others, where there is a window for each
  if (opened && woWindowModel == WoWindowModel.windows) await woOfferRecovered(parent, open: open);
}

Future<void> _confirmDelete(
    WxWindow parent, List<WoRecovered> all, int index, Future<void> Function(WoRecovered document) open) async {
  final WxMessageDialog question = WxMessageDialog(
      parent, woTr('Delete the backup of {name}?', args: <String, String>{'name': all[index].name}),
      caption: 'WxOffice', style: wxYES_NO | wxICON_WARNING);
  question.setExtendedMessage(woTr('The changes that were not saved will be lost.'));
  question.setYesNoLabels(woTr('Delete'), woTr('Cancel'));
  question.showModal((int ret, Object? _) {
    if (ret == wxID_YES) unawaited(all.removeAt(index).delete());
    if (all.isEmpty) {
      _asking = false;
    } else {
      Timer.run(() => _showRecovered(parent, all, open));
    }
  });
}

void _confirmDeleteAll(
    WxWindow parent, List<WoRecovered> all, Future<void> Function(WoRecovered document) open) {
  final WxMessageDialog question = WxMessageDialog(
      parent, woTr('Delete the backups of all {count} documents?', args: <String, String>{'count': '${all.length}'}),
      caption: 'WxOffice', style: wxYES_NO | wxICON_WARNING);
  question.setExtendedMessage(woTr('The changes that were not saved will be lost.'));
  question.setYesNoLabels(woTr('Delete all'), woTr('Cancel'));
  question.showModal((int ret, Object? _) {
    if (ret != wxID_YES) {
      Timer.run(() => _showRecovered(parent, all, open));
      return;
    }
    for (final WoRecovered document in all) {
      unawaited(document.delete());
    }
    _asking = false;
  });
}

// ---- Files ----

// Every run of wxoffice (in a browser every tab) has a folder of its own,
// with two files for each document.
final String _instance = _newId();
final String _ownFolder = '$woRecoveryFolder/$_instance';
const String _dataEnd = '.data';
const String _aboutEnd = '.json';
Future<void>? _held;
final WxFileStore? _store = woRecoveryStore();

String _newId() {
  final Random random = Random.secure();
  return <String>[for (int i = 0; i < 4; i++) random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0')].join();
}

Future<void> _last = Future<void>.value();

// Runs [action] after those before it: a backup is not deleted while it is
// written. False if it fails.
Future<bool> _inOrder(Future<bool> Function() action) {
  final Future<bool> result = _last.then((_) => action()).then((bool ok) => ok, onError: (Object _) => false);
  _last = result;
  return result;
}

Future<bool> _delete(String folder, String id) async {
  final WxFileStore? store = _store;
  if (store == null) return false;
  await store.delete('$folder/$id$_dataEnd');
  await store.delete('$folder/$id$_aboutEnd');
  return true;
}
