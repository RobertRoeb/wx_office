// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Files by their path, for the commands of programs (the MCP server).

import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'real_path.dart';
import 'recovery_place.dart';

/// The file [path] in [place]: `computer` (an absolute path; not in a
/// browser), `browser` (the storage of the browser) or the name of a
/// registered file store. Without a place the computer, in a browser its
/// storage. Throws a [WoCommandException] if there is none.
WxFileStoreFile woFileAt(String path, {String? place}) {
  if (path.trim().isEmpty) throw const WoCommandException('the path is empty');
  final String at = place ?? woPlaces().first;
  if (!woPlaces().contains(at)) {
    throw WoCommandException('there is no place "$at" here (there are ${woPlaces().join(', ')})', WoCommandError.notFound);
  }
  switch (at) {
    case 'computer':
      if (!RegExp(r'^(/|\\\\|[A-Za-z]:[\\/])').hasMatch(path)) {
        throw WoCommandException('"$path" is not an absolute path');
      }
      return WxLocalFileStore.fileOf(path);
    case 'browser':
      return WxFileStoreFile(WxBrowserFileStore(), wxFileStoreNormalise(path));
  }
  final WxFileStore store = WxFileStore.getRegistered().firstWhere((WxFileStore s) => s.getName() == at);
  return WxFileStoreFile(store, wxFileStoreNormalise(path));
}

/// The places that [woFileAt] knows here.
List<String> woPlaces() => <String>[
      if (wxIsWeb()) 'browser' else 'computer',
      for (final WxFileStore store in WxFileStore.getRegistered())
        if (store.isAvailable()) store.getName(),
    ];

/// Whether the file [path] in [place] (see [woFileAt]) is in one of the
/// folders of [grant], also when symbolic links are followed. Paths with `..`
/// never are.
bool woIsAllowed(WoGrant grant, String path, {String? place}) {
  final String at = place ?? woPlaces().first;
  List<String>? parts(String path) {
    final List<String> result = <String>[
      for (final String part in (at == 'computer' ? woRealPath(path) : path).split(RegExp(wxIsWeb() ? '/' : r'[\\/]')))
        if (part.isNotEmpty && part != '.') part,
    ];
    return result.contains('..') ? null : result;
  }

  // (before the links are followed, which would resolve them)
  if (path.split(RegExp(r'[\\/]')).contains('..')) return false;
  final List<String>? file = parts(path);
  if (file == null) return false;
  for (final WoFolder folder in grant.folders) {
    if (folder.place != at) continue;
    final List<String>? inside = parts(folder.path);
    if (inside == null || file.length <= inside.length) continue;
    bool same = true;
    for (int i = 0; i < inside.length; i++) {
      same = same && inside[i] == file[i];
    }
    if (same) return true;
  }
  return false;
}

/// Whether both are the same file.
bool woIsSameFile(WxFileStoreFile a, WxFileStoreFile b) =>
    a.path == b.path && a.store.runtimeType == b.store.runtimeType && a.store.getName() == b.store.getName();

/// Whether both are one file, also if their paths are written differently (symbolic links, on
/// Windows capital letters). Never for files that were given to a browser: only their names are known.
bool woIsOneFile(WxFileStoreFile a, WxFileStoreFile b) {
  final String? one = woLocalPath(a), other = woLocalPath(b);
  if (one != null && other != null) {
    String real(String path) {
      final String found = woRealPath(path);
      return wxIsMSW() ? found.replaceAll('/', r'\').toLowerCase() : found;
    }

    return real(one) == real(other);
  }
  // (the stores that keep their files; that of a file given to a browser is another one each time)
  final bool isPlace = a.store is WxBrowserFileStore ||
      WxFileStore.getRegistered().any((WxFileStore s) => s.runtimeType == a.store.runtimeType);
  return isPlace && woIsSameFile(a, b);
}

/// The command `file.folders`: the folders of the [WoGrant] of the program.
WoCommand<Object> woFoldersCommand() => WoDataCommand(
    id: 'file.folders',
    label: 'file.folders',
    access: WoAccess.files,
    description: 'The folders in which the user allows to open, save and export files',
    specs: const <WoParamSpec>[],
    run: (WoParamReader p) => <String, Object?>{
          'folders': <Object?>[
            for (final WoFolder f in p.grant?.folders ?? const <WoFolder>[])
              <String, Object?>{'place': f.place, 'path': f.path},
          ],
        });

/// Throws a [WoCommandException] unless the program that calls with [p] may
/// use the file [path] (its parameter `place` says where).
void woCheckFolder(WoParamReader p, String path) {
  final WoGrant? grant = p.grant;
  if (grant == null || woIsAllowed(grant, path, place: p.optionalString('place'))) return;
  throw WoCommandException('the user has not allowed "$path", see file.folders', WoCommandError.notAllowed);
}

/// The file that the parameters `path`, `place` and `overwrite` of [p] name,
/// to be written; [extension] is added if it is missing. Refused outside of
/// the folders of the user, and if there is a file already that may not be
/// replaced. [current], the file of the document, is always allowed.
Future<WxFileStoreFile> woFileToWrite(WoParamReader p, String extension, {WxFileStoreFile? current}) async {
  final String name = p.string('path');
  final String path = name.toLowerCase().endsWith(extension) ? name : '$name$extension';
  final WxFileStoreFile file = woFileAt(path, place: p.optionalString('place'));
  if (current != null && woIsSameFile(file, current)) return file;
  woCheckFolder(p, path);
  if (p.optionalBoolean('overwrite') ?? false) return file;
  if (await file.store.exists(file.path)) {
    throw WoCommandException('${file.path} exists already: give "overwrite" to replace it', WoCommandError.failed);
  }
  return file;
}

/// The contents of the file that the parameters `path` and `place` of [p]
/// name. A program needs [WoAccess.files] for it, whatever its command needs
/// otherwise, and the file must be in a folder of the user.
Future<Uint8List> woReadFileFor(WoParamReader p) async {
  final String path = p.string('path');
  final WoGrant? grant = p.grant;
  if (grant != null && !grant.access.includes(WoAccess.files)) {
    throw const WoCommandException('the user has not allowed files: only pictures given as "data" or by the '
        'number of their window can be used', WoCommandError.notAllowed);
  }
  final WxFileStoreFile file = woFileAt(path, place: p.optionalString('place'));
  woCheckFolder(p, path);
  if (!await file.store.exists(file.path)) {
    throw WoCommandException('there is no file ${file.path}', WoCommandError.notFound);
  }
  return file.read();
}
