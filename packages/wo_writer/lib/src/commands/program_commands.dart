// The commands of a main window for programs (the MCP server): files by their
// path, without a dialog.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'real_path.dart';

/// What [woFileCommands] need from the window.
abstract interface class WoProgramFileHost {
  /// Reads [file] and shows it: in this window if it shows an untouched new
  /// document or can only show one, else in a new one. Returns whether it is
  /// this window. Throws a [WoCommandException] if this window would have to
  /// drop changes that are not saved, and what reading throws.
  Future<bool> openForProgram(WxFileStoreFile file);

  /// Shows a new empty document, see [openForProgram].
  bool createForProgram();

  /// The file of the document, null if it has none yet.
  WxFileStoreFile? get currentFile;

  /// Writes the document into [file], which is its file from now on.
  Future<void> saveForProgram(WxFileStoreFile file);

  /// Writes the document as PDF into [file].
  Future<void> exportForProgram(WxFileStoreFile file);
}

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

/// The commands on files for programs: `file.open_path`, `file.create`,
/// `file.save_to`, `file.export_pdf_to` and `file.folders`. They need
/// [WoAccess.files], and files are read and written only in the folders of the
/// [WoGrant].
List<WoCommand<Object>> woFileCommands(WoProgramFileHost host) {
  const WoParamSpec path = WoParamSpec('path', WoParamType.string, description: 'Absolute path of the file');
  const WoParamSpec place = WoParamSpec('place', WoParamType.string,
      required: false, description: 'computer, browser (its storage) or a file service; the first one there is if left out');
  const WoParamSpec overwrite = WoParamSpec('overwrite', WoParamType.boolean,
      required: false, description: 'Whether another file of this name may be replaced; no if left out');

  void checkFolder(WoParamReader p, String path) {
    final WoGrant? grant = p.grant;
    if (grant == null || woIsAllowed(grant, path, place: p.optionalString('place'))) return;
    throw WoCommandException('the user has not allowed "$path", see file.folders', WoCommandError.notAllowed);
  }

  Future<WxFileStoreFile> target(WoParamReader p, String extension) async {
    final String name = p.string('path');
    final String path = name.toLowerCase().endsWith(extension) ? name : '$name$extension';
    final WxFileStoreFile file = woFileAt(path, place: p.optionalString('place'));
    final WxFileStoreFile? current = host.currentFile;
    if (current != null && woIsSameFile(file, current)) return file;
    checkFolder(p, path);
    if (p.optionalBoolean('overwrite') ?? false) return file;
    if (await file.store.exists(file.path)) {
      throw WoCommandException('${file.path} exists already: give "overwrite" to replace it', WoCommandError.failed);
    }
    return file;
  }

  Map<String, Object?> described(WxFileStoreFile file) =>
      <String, Object?>{'name': file.name, 'location': '${file.store.getName()}${file.path}'};

  return <WoCommand<Object>>[
    WoDataCommand(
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
            }),
    WoDataCommand(
        id: 'file.open_path',
        label: woTrMark('Open'),
        access: WoAccess.files,
        description: 'Opens a .docx file. "sameWindow" tells whether this window shows it now, or a new one',
        specs: const <WoParamSpec>[path, place],
        run: (WoParamReader p) async {
          final WxFileStoreFile file = woFileAt(p.string('path'), place: p.optionalString('place'));
          checkFolder(p, p.string('path'));
          if (!await file.store.exists(file.path)) {
            throw WoCommandException('there is no file ${file.path}', WoCommandError.notFound);
          }
          return <String, Object?>{'sameWindow': await host.openForProgram(file), ...described(file)};
        }),
    WoDataCommand(
        id: 'file.create',
        label: woTrMark('New document'),
        access: WoAccess.files,
        description: 'Shows a new empty document; "sameWindow" as with file.open_path',
        specs: const <WoParamSpec>[],
        run: (WoParamReader p) => <String, Object?>{'sameWindow': host.createForProgram()}),
    WoDataCommand(
        id: 'file.save_to',
        label: woTrMark('Save'),
        access: WoAccess.files,
        description: 'Saves the document as .docx: into its own file, or with a path into that one, which is its '
            'file from then on',
        specs: const <WoParamSpec>[
          WoParamSpec('path', WoParamType.string, required: false, description: 'Absolute path of the file'),
          place,
          overwrite,
        ],
        run: (WoParamReader p) async {
          final WxFileStoreFile? current = host.currentFile;
          if (p.optionalString('path') == null && current == null) {
            throw const WoCommandException('file.save_to: the document has no file yet, "path" is needed');
          }
          final WxFileStoreFile file = p.optionalString('path') == null ? current! : await target(p, '.docx');
          await host.saveForProgram(file);
          return described(file);
        }),
    WoDataCommand(
        id: 'file.export_pdf_to',
        label: woTrMark('Export as PDF'),
        access: WoAccess.files,
        description: 'Writes the document as a PDF file',
        specs: const <WoParamSpec>[path, place, overwrite],
        run: (WoParamReader p) async {
          final WxFileStoreFile file = await target(p, '.pdf');
          await host.exportForProgram(file);
          return described(file);
        }),
  ];
}

/// The command `doc.page_picture`: a page as a PNG file, base64 in `png`, for
/// an agent to check its work. [pictureOf] makes it, null if there is no such
/// page; [zoom] 1 is 96 pixels per inch.
WoCommand<Object> woPictureCommand(Future<Uint8List?> Function(int page, double zoom) pictureOf) => WoDataCommand(
    id: 'doc.page_picture',
    label: 'doc.page_picture',
    access: WoAccess.read,
    description: 'A picture of a page as it is printed, to check the layout',
    specs: const <WoParamSpec>[
      WoParamSpec('page', WoParamType.integer, minimum: 1, description: 'From 1; doc.info tells how many there are'),
      WoParamSpec('zoom', WoParamType.integer,
          required: false, minimum: 25, maximum: 200, description: 'Percent; 100 (96 pixels per inch) if left out'),
    ],
    run: (WoParamReader p) async {
      final int page = p.integer('page');
      final Uint8List? png = await pictureOf(page, (p.optionalInteger('zoom') ?? 100) / 100);
      if (png == null) throw WoCommandException('there is no page $page', WoCommandError.notFound);
      return <String, Object?>{'page': page, 'png': base64Encode(png)};
    });
