// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands of a drawing window for programs (the MCP server).

import 'package:wo_automation/drawing.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// What [woDrawingFileCommands] need from the window.
abstract interface class WoDrawingFileHost {
  /// The file of the drawing, null if it has none.
  WxFileStoreFile? get currentFile;

  /// Writes the drawing as SVG into [file], which is its file from now on. Throws what writing
  /// throws.
  Future<void> saveForProgram(WxFileStoreFile file);

  /// Writes the drawing as PDF into [file].
  Future<void> exportForProgram(WxFileStoreFile file);
}

/// The commands on files for programs, `drawing.save_to`, `drawing.export_to` and `file.folders`.
/// They need [WoAccess.files]; files are written only in the folders of the
/// [WoGrant].
List<WoCommand<Object>> woDrawingFileCommands(WoDrawingFileHost host) {
  const WoParamSpec place = WoParamSpec('place', WoParamType.string,
      required: false, description: 'computer or a file service; the first one there is if left out');
  const WoParamSpec overwrite = WoParamSpec('overwrite', WoParamType.boolean,
      required: false, description: 'Whether another file of this name may be replaced; no if left out');
  Map<String, Object?> written(WxFileStoreFile file) =>
      <String, Object?>{'name': file.name, 'location': '${file.store.getName()}${file.path}'};

  return <WoCommand<Object>>[
    woFoldersCommand(),
    WoDataCommand(
        id: 'drawing.save_to',
        label: woTrMark('Save'),
        access: WoAccess.files,
        description: 'Saves the drawing as .svg: into its own file, or with a path into that one, which is its file '
            'from then on',
        specs: const <WoParamSpec>[
          WoParamSpec('path', WoParamType.string, required: false, description: 'Absolute path of the file'),
          place,
          overwrite,
        ],
        run: (WoParamReader p) async {
          final WxFileStoreFile? current = host.currentFile;
          if (p.optionalString('path') == null && current == null) {
            throw const WoCommandException('drawing.save_to: the drawing has no file yet, "path" is needed');
          }
          final WxFileStoreFile file =
              p.optionalString('path') == null ? current! : await woFileToWrite(p, '.svg', current: current);
          await host.saveForProgram(file);
          return written(file);
        }),
    WoDataCommand(
        id: 'drawing.export_to',
        label: woTrMark('Export as PDF'),
        access: WoAccess.files,
        description: 'Writes the drawing as .pdf; its own file stays the same',
        specs: const <WoParamSpec>[
          WoParamSpec('path', WoParamType.string, description: 'Absolute path of the file'),
          place,
          overwrite,
        ],
        run: (WoParamReader p) async {
          final WxFileStoreFile file = await woFileToWrite(p, '.pdf');
          await host.exportForProgram(file);
          return written(file);
        }),
  ];
}

/// All commands of a drawing window for programs, for the list of tools while
/// there is no window; they are never run.
List<WoCommand<Object>> woDrawProgramCommands() {
  final _NoWindow host = _NoWindow();
  return <WoCommand<Object>>[...woDrawingCommands(host), ...woDrawingFileCommands(host)];
}

class _NoWindow implements WoDrawingHost, WoDrawingFileHost {
  @override
  final WoDrawingHistory history = WoDrawingHistory(WoDrawing(1, 1));

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
