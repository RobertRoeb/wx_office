// The commands of a paint window.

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
  void openImage();

  /// Lets the user open an image in a new browser tab (wxDart Web);
  /// otherwise the same as [openImage].
  void openInNewTab();

  /// Opens the image at [path], one of `woRecentFiles`.
  void openRecent(String path);
  void saveImage();
  void saveImageAs();
  void closeImage();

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
/// | `edit.undo`, `edit.redo` | the history of the image |
/// | `paint.line`, `paint.rectangle`, `paint.filled_rectangle` | choose the tool |
/// | `paint.colour` | the colour (`colour`: `#rrggbb`) |
/// | `paint.width` | the width of lines (`pixels`) |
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
        label: woTrMark('New image'),
        icon: 'file.new',
        shortcut: const WoShortcut('N', primary: true),
        execute: host.newImage,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.open',
        label: woTrMark('Open'),
        icon: 'file.open',
        shortcut: const WoShortcut('O', primary: true),
        execute: host.openImage,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.open_in_tab',
        label: woTrMark('Open in a new tab'),
        icon: 'file.open',
        execute: host.openInNewTab,
        isEnabled: () => !host.isEmbedded),
    WoCommand<String>(
        id: 'file.open_recent',
        label: woTrMark('Open recent'),
        icon: 'file.recent',
        codec: const WoStringParamCodec('path'),
        execute: host.openRecent,
        isEnabled: () => !host.isEmbedded),
    WoSimpleCommand(
        id: 'file.save',
        label: woTrMark('Save'),
        icon: 'file.save',
        shortcut: const WoShortcut('S', primary: true),
        execute: host.saveImage),
    WoSimpleCommand(
        id: 'file.save_as',
        label: woTrMark('Save as'),
        icon: 'file.save_as',
        shortcut: const WoShortcut('S', primary: true, shift: true),
        execute: host.saveImageAs),
    WoSimpleCommand(
        id: 'file.close',
        label: woTrMark('Close'),
        icon: 'file.close',
        shortcut: const WoShortcut('W', primary: true),
        execute: host.closeImage),
    WoSimpleCommand(
        id: 'file.save_and_close',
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
            woTrMark('Undo'),
            const WoRibbonTools(<List<WoRibbonButton>>[
              <WoRibbonButton>[WoRibbonButton('edit.undo'), WoRibbonButton('edit.redo')],
            ]),
            icon: 'edit.undo'),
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
