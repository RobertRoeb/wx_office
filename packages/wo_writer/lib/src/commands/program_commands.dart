// The commands of a main window for programs (the MCP server): files by their
// path, without a dialog.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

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
  final String at = place ?? (wxIsWeb() ? 'browser' : 'computer');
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

/// Whether both are the same file.
bool woIsSameFile(WxFileStoreFile a, WxFileStoreFile b) =>
    a.path == b.path && a.store.runtimeType == b.store.runtimeType && a.store.getName() == b.store.getName();

/// The commands on files for programs: `file.open_path`, `file.create`,
/// `file.save_to` and `file.export_pdf_to`.
List<WoCommand<Object>> woFileCommands(WoProgramFileHost host) {
  const WoParamSpec path = WoParamSpec('path', WoParamType.string, description: 'Absolute path of the file');
  const WoParamSpec place = WoParamSpec('place', WoParamType.string,
      required: false, description: 'computer, browser (its storage) or a file service; the first one there is if left out');
  const WoParamSpec overwrite = WoParamSpec('overwrite', WoParamType.boolean,
      required: false, description: 'Whether another file of this name may be replaced; no if left out');

  Future<WxFileStoreFile> target(WoParamReader p, String extension) async {
    final String name = p.string('path');
    final WxFileStoreFile file =
        woFileAt(name.toLowerCase().endsWith(extension) ? name : '$name$extension', place: p.optionalString('place'));
    final WxFileStoreFile? current = host.currentFile;
    if (p.optionalBoolean('overwrite') ?? false) return file;
    if (current != null && woIsSameFile(file, current)) return file;
    if (await file.store.exists(file.path)) {
      throw WoCommandException('${file.path} exists already: give "overwrite" to replace it', WoCommandError.failed);
    }
    return file;
  }

  Map<String, Object?> described(WxFileStoreFile file) =>
      <String, Object?>{'name': file.name, 'location': '${file.store.getName()}${file.path}'};

  return <WoCommand<Object>>[
    WoDataCommand(
        id: 'file.open_path',
        label: woTrMark('Open'),
        description: 'Opens a .docx file. "sameWindow" tells whether this window shows it now, or a new one',
        specs: const <WoParamSpec>[path, place],
        run: (WoParamReader p) async {
          final WxFileStoreFile file = woFileAt(p.string('path'), place: p.optionalString('place'));
          if (!await file.store.exists(file.path)) {
            throw WoCommandException('there is no file ${file.path}', WoCommandError.notFound);
          }
          return <String, Object?>{'sameWindow': await host.openForProgram(file), ...described(file)};
        }),
    WoDataCommand(
        id: 'file.create',
        label: woTrMark('New document'),
        description: 'Shows a new empty document; "sameWindow" as with file.open_path',
        specs: const <WoParamSpec>[],
        run: (WoParamReader p) => <String, Object?>{'sameWindow': host.createForProgram()}),
    WoDataCommand(
        id: 'file.save_to',
        label: woTrMark('Save'),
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
        description: 'Writes the document as a PDF file',
        specs: const <WoParamSpec>[path, place, overwrite],
        run: (WoParamReader p) async {
          final WxFileStoreFile file = await target(p, '.pdf');
          await host.exportForProgram(file);
          return described(file);
        }),
  ];
}
