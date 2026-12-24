// The selection of the user, for programs.

part of '../wo_automation.dart';

class _SelectionCommands extends _DocumentCommands {
  _SelectionCommands(WoSelectionHost super.host);

  WoSelectionHost get _window => host as WoSelectionHost;

  List<WoCommand<Object>> create() => <WoCommand<Object>>[
        WoDataCommand(
            id: 'doc.selection',
            label: 'doc.selection',
            description: 'What the user has selected, or where the caret is (both ends the same)',
            specs: const <WoParamSpec>[],
            access: WoAccess.read,
            run: (WoParamReader p) {
              _ensureIds();
              final WoTextSelection? s = _window.selection;
              return <String, Object?>{
                if (s != null) ...<String, Object?>{'anchor': _placeJson(s.anchor), 'caret': _placeJson(s.caret)},
                'version': history.version,
              };
            }),
        WoDataCommand(
            id: 'doc.select',
            label: 'doc.select',
            description: 'Selects text for the user and shows it. The commands that work on the selection '
                '(format.…, table.…, layout.… and others) then work on it',
            specs: const <WoParamSpec>[_paragraphSpec, _startSpec, _endParagraphSpec, _endSpec],
            run: (WoParamReader p) {
              _ensureIds();
              final (WoTextPoint start, WoTextPoint end) = _range(p);
              _window.select((anchor: start, caret: end));
              return const <String, Object?>{};
            }),
      ];
}
