// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands of a paint window for programs (the MCP server).

import 'package:wo_automation/image.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// What [woImageFileCommands] need from the window.
abstract interface class WoImageFileHost {
  /// The file of the image, null if it has none.
  WxFileStoreFile? get currentFile;

  /// Writes the image as PNG into [file], which is its file from now on (for
  /// an image in a document it is a copy). Throws what writing throws.
  Future<void> saveForProgram(WxFileStoreFile file);
}

/// The commands on files for programs, `image.save_to` and `file.folders`.
/// They need [WoAccess.files]; files are written only in the folders of the
/// [WoGrant].
List<WoCommand<Object>> woImageFileCommands(WoImageFileHost host) => <WoCommand<Object>>[
      woFoldersCommand(),
      WoDataCommand(
          id: 'image.save_to',
          label: woTrMark('Save'),
          access: WoAccess.files,
          description: 'Saves the image as .png: into its own file, or with a path into that one, which is its file '
              'from then on',
          specs: const <WoParamSpec>[
            WoParamSpec('path', WoParamType.string, required: false, description: 'Absolute path of the file'),
            WoParamSpec('place', WoParamType.string,
                required: false, description: 'computer or a file service; the first one there is if left out'),
            WoParamSpec('overwrite', WoParamType.boolean,
                required: false, description: 'Whether another file of this name may be replaced; no if left out'),
          ],
          run: (WoParamReader p) async {
            final WxFileStoreFile? current = host.currentFile;
            if (p.optionalString('path') == null && current == null) {
              throw const WoCommandException('image.save_to: the image has no file yet, "path" is needed');
            }
            final WxFileStoreFile file =
                p.optionalString('path') == null ? current! : await woFileToWrite(p, '.png', current: current);
            await host.saveForProgram(file);
            return <String, Object?>{'name': file.name, 'location': '${file.store.getName()}${file.path}'};
          }),
    ];

/// All commands of a paint window for programs, for the list of tools while
/// there is no window; they are never run.
List<WoCommand<Object>> woPaintProgramCommands() {
  final _NoWindow host = _NoWindow();
  return <WoCommand<Object>>[...woImageCommands(host), ...woImageFileCommands(host)];
}

class _NoWindow implements WoImageHost, WoImageFileHost {
  @override
  final WoImageHistory history = WoImageHistory(WoImage(1, 1));

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
