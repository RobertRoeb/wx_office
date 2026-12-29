// The commands of a paint window.

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';

import 'paint_state.dart';

/// What the commands of [woCreatePaintCommands] act on: the paint window.
abstract interface class WoPaintCommandHost {
  /// The tool, colour and width of the window.
  WoPaintState get state;

  /// The image shown and its undo history.
  WoImageHistory get history;

  /// Whether the image is in a document: Save puts it there.
  bool get isEmbedded;

  /// Saves the image, then closes the window.
  void saveAndClose();

  /// File commands, as in the word processor.
  void newImage();

  /// Shows the image on the clipboard as a new one.
  void newFromClipboard();
  void openImage();

  /// Lets the user open an image in a new browser tab (wxDart Web);
  /// otherwise the same as [openImage].
  void openInNewTab();

  /// Opens the image at [path], one of `woRecentFiles`.
  void openRecent(String path);
  void saveImage();
  void saveImageAs();
  void closeImage();

  /// Whether a part of the image is selected.
  bool get hasSelection;

  /// The selected part and the clipboard.
  void cut();
  void copy();
  void paste();
  void deleteSelection();
  void selectAll();
  void deselect();

  /// Leaves only the selected part of the image.
  void crop();

  /// What agents may do in this window, null if they may not work in it.
  WoAccess? get agentAccess;
  void setAgentAccess(WoAccess? access);

  /// The ribbon and the status line show [state] again.
  void stateChanged();
}

/// The commands of a paint window.
///
/// | Id | Does |
/// | --- | --- |
/// | `file.new`, `file.open`, `file.save`, `file.save_as`, `file.close` | the image file (PNG) |
/// | `file.open_in_tab` | open an image in a new browser tab (wxDart Web) |
/// | `file.save_and_close` | puts the image into its document and goes back there |
/// | `file.new_from_clipboard` | a new image with the picture on the clipboard |
/// | `edit.undo`, `edit.redo` | the history of the image |
/// | `edit.cut`, `edit.copy`, `edit.delete` | the selected part |
/// | `edit.paste` | the picture on the clipboard, as a piece that can be moved |
/// | `edit.select_all`, `edit.deselect` | the selection |
/// | `paint.crop` | leaves only the selected part |
/// | `paint.select` | choose the tool that selects and moves |
/// | `paint.line`, `paint.rectangle`, `paint.filled_rectangle` | choose the tool |
/// | `paint.colour` | the colour (`colour`: `#rrggbb`) |
/// | `paint.width` | the width of lines (`pixels`) |
/// | `file.agents_off`, `_read`, `_edit` | what AI agents may do in this window |
///
/// The commands for programs (`image.*`) are in `package:wo_automation/image.dart`
/// and [woImageFileCommands].
List<WoCommand<Object>> woCreatePaintCommands(WoPaintCommandHost host) {
  final WoPaintState state = host.state;

  WoSimpleCommand tool(String id, String label, WoPaintTool value) => WoSimpleCommand(
      id: id,
      label: label,
      icon: id,
      execute: () {
        state.tool = value;
        host.stateChanged();
      },
      isChecked: () => state.tool == value);

  return <WoCommand<Object>>[
    WoSimpleCommand(
        id: 'file.new',
        use: WoCommandUse.user,
        label: woTrMark('New image'),
        icon: 'file.new',
        shortcut: const WoShortcut('N', primary: true),
        execute: host.newImage,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.new_from_clipboard',
        use: WoCommandUse.user,
        label: woTrMark('New from clipboard'),
        icon: 'edit.paste',
        shortcut: const WoShortcut('N', primary: true, shift: true),
        execute: host.newFromClipboard,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.open',
        use: WoCommandUse.user,
        label: woTrMark('Open'),
        icon: 'file.open',
        shortcut: const WoShortcut('O', primary: true),
        execute: host.openImage,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.open_in_tab',
        use: WoCommandUse.user,
        label: woTrMark('Open in a new tab'),
        icon: 'file.open',
        execute: host.openInNewTab,
        isEnabled: () => !host.isEmbedded),
    WoCommand<String>(
        id: 'file.open_recent',
        use: WoCommandUse.user,
        label: woTrMark('Open recent'),
        icon: 'file.recent',
        codec: const WoStringParamCodec('path'),
        execute: host.openRecent,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.save',
        use: WoCommandUse.user,
        label: woTrMark('Save'),
        icon: 'file.save',
        shortcut: const WoShortcut('S', primary: true),
        execute: host.saveImage),
    WoSimpleCommand(
        id: 'file.save_as',
        use: WoCommandUse.user,
        label: woTrMark('Save as'),
        icon: 'file.save_as',
        shortcut: const WoShortcut('S', primary: true, shift: true),
        execute: host.saveImageAs),
    WoSimpleCommand(
        id: 'file.close',
        use: WoCommandUse.user,
        label: woTrMark('Close'),
        icon: 'file.close',
        shortcut: const WoShortcut('W', primary: true),
        execute: host.closeImage),
    WoSimpleCommand(
        id: 'file.save_and_close',
        use: WoCommandUse.user,
        label: woTrMark('Save and close'),
        icon: 'file.save',
        execute: host.saveAndClose),
    WoSimpleCommand(
        id: 'edit.undo',
        label: woTrMark('Undo'),
        icon: 'edit.undo',
        shortcut: const WoShortcut('Z', primary: true),
        execute: () => host.history.undo(),
        isEnabled: () => host.history.canUndo),
    WoSimpleCommand(
        id: 'edit.redo',
        label: woTrMark('Redo'),
        icon: 'edit.redo',
        shortcut: const WoShortcut('Y', primary: true),
        execute: () => host.history.redo(),
        isEnabled: () => host.history.canRedo),
    WoSimpleCommand(
        id: 'edit.cut',
        use: WoCommandUse.user,
        label: woTrMark('Cut'),
        icon: 'edit.cut',
        shortcut: const WoShortcut('X', primary: true),
        execute: host.cut,
        isEnabled: () => host.hasSelection),
    WoSimpleCommand(
        id: 'edit.copy',
        use: WoCommandUse.user,
        label: woTrMark('Copy'),
        icon: 'edit.copy',
        shortcut: const WoShortcut('C', primary: true),
        execute: host.copy,
        isEnabled: () => host.hasSelection),
    WoSimpleCommand(
        id: 'edit.paste',
        use: WoCommandUse.user,
        label: woTrMark('Paste'),
        icon: 'edit.paste',
        shortcut: const WoShortcut('V', primary: true),
        execute: host.paste),
    WoSimpleCommand(
        id: 'edit.delete',
        label: woTrMark('Delete'),
        icon: 'edit.delete',
        shortcut: const WoShortcut('Delete'),
        execute: host.deleteSelection,
        isEnabled: () => host.hasSelection),
    WoSimpleCommand(
        id: 'edit.select_all',
        label: woTrMark('Select all'),
        icon: 'paint.select_all',
        shortcut: const WoShortcut('A', primary: true),
        execute: host.selectAll),
    WoSimpleCommand(
        id: 'edit.deselect',
        label: woTrMark('Select nothing'),
        shortcut: const WoShortcut('Escape'),
        execute: host.deselect,
        isEnabled: () => host.hasSelection),
    WoSimpleCommand(
        id: 'paint.crop',
        label: woTrMark('Crop'),
        icon: 'paint.crop',
        execute: host.crop,
        isEnabled: () => host.hasSelection),
    // (for the user alone: an agent must not give itself more rights)
    for (final (String id, String label, WoAccess? access) in <(String, String, WoAccess?)>[
      ('file.agents_off', woTrMark('No AI agents in this window'), null),
      ('file.agents_read', woTrMark('Let AI agents look at this image'), WoAccess.read),
      ('file.agents_edit', woTrMark('Let AI agents look at this image and change it'), WoAccess.edit),
    ])
      WoSimpleCommand(
          id: id,
          use: WoCommandUse.user,
          label: label,
          execute: () => host.setAgentAccess(access),
          isChecked: () => host.agentAccess == access,
          isEnabled: () => woAgentGate != null),
    tool('paint.select', woTrMark('Select'), WoPaintTool.select),
    tool('paint.line', woTrMark('Line'), WoPaintTool.line),
    tool('paint.rectangle', woTrMark('Rectangle'), WoPaintTool.rectangle),
    tool('paint.filled_rectangle', woTrMark('Filled rectangle'), WoPaintTool.filledRectangle),
    WoCommand<String>(
        id: 'paint.colour',
        label: woTrMark('Colour'),
        icon: 'paint.colour',
        codec: const WoStringParamCodec('colour', description: 'CSS colour like #ff0000'),
        execute: (String colour) {
          state.colour = colour;
          host.stateChanged();
        }),
    WoCommand<int>(
        id: 'paint.width',
        label: woTrMark('Line width'),
        icon: 'paint.width',
        codec: const WoIntParamCodec('pixels', description: 'Width of lines in pixels'),
        execute: (int pixels) {
          state.width = pixels.clamp(1, 100);
          host.stateChanged();
        }),
  ];
}

/// The ribbon of a paint window. [isEmbedded]: for an image in a document,
/// with a button that goes back there.
List<WoRibbonTab> woPaintRibbonTabs(WoPaintState state, {bool isEmbedded = false}) => <WoRibbonTab>[
      WoRibbonTab(woTrMark('Home'), <WoRibbonGroup>[
        if (isEmbedded)
          WoRibbonGroup(
              woTrMark('Document'), const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('file.save_and_close')]),
              icon: 'file.save'),
        WoRibbonGroup(
            woTrMark('Clipboard'),
            const WoRibbonTools(<List<WoRibbonButton>>[
              <WoRibbonButton>[WoRibbonButton('edit.undo'), WoRibbonButton('edit.copy'), WoRibbonButton('edit.cut')],
              <WoRibbonButton>[WoRibbonButton('edit.redo'), WoRibbonButton('edit.paste'), WoRibbonButton('edit.delete')],
            ]),
            icon: 'edit.paste'),
        WoRibbonGroup(
            woTrMark('Selection'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('paint.select'),
              WoRibbonButton('edit.select_all'),
              WoRibbonButton('paint.crop'),
            ]),
            icon: 'paint.select'),
        WoRibbonGroup(
            woTrMark('Shapes'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('paint.line'),
              WoRibbonButton('paint.rectangle'),
              WoRibbonButton('paint.filled_rectangle'),
            ]),
            icon: 'paint.line'),
        WoRibbonGroup(
            woTrMark('Colour'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('paint.colour',
                  menu: <WoMenuEntry>[
                    for (final (String label, String colour) in _colours)
                      WoMenuEntry('paint.colour', label: label, params: <String, Object?>{'colour': colour}, colour: colour),
                  ],
                  mainParams: () => <String, Object?>{'colour': state.colour},
                  colour: () => state.colour),
            ]),
            icon: 'paint.colour'),
        WoRibbonGroup(
            woTrMark('Size'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('paint.width', menu: <WoMenuEntry>[
                for (final int width in woPaintWidths)
                  WoMenuEntry('paint.width',
                      label: woTr('{pixels} px', args: <String, String>{'pixels': '$width'}),
                      params: <String, Object?>{'pixels': width}),
              ]),
            ]),
            icon: 'paint.width'),
      ]),
    ];

final List<(String, String)> _colours = <(String, String)>[
  (woTrMark('Black'), '#000000'),
  (woTrMark('Grey'), '#7f7f7f'),
  (woTrMark('White'), '#ffffff'),
  (woTrMark('Dark red'), '#c00000'),
  (woTrMark('Red'), '#ff0000'),
  (woTrMark('Orange'), '#ffc000'),
  (woTrMark('Yellow'), '#ffff00'),
  (woTrMark('Green'), '#00b050'),
  (woTrMark('Light blue'), '#00b0f0'),
  (woTrMark('Blue'), '#0070c0'),
  (woTrMark('Purple'), '#7030a0'),
];
