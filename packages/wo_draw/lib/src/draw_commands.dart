// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands and the ribbon of a drawing window.

import 'package:wo_automation/drawing.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_shell/wo_shell.dart';

import 'draw_state.dart';

/// What the commands of [woCreateDrawCommands] act on: the drawing window.
abstract interface class WoDrawCommandHost {
  /// The tool and the style of the window.
  WoDrawState get state;

  /// The drawing shown and its undo history.
  WoDrawingHistory get history;

  /// The selected elements.
  List<WoDrawingElement> get selection;

  /// Whether the drawing belongs to a document, where Save puts it.
  bool get isEmbedded;

  /// File commands, as in the word processor.
  void newDrawing();
  void openDrawing();

  /// Lets the user open a drawing in a new browser tab (wxDart Web); otherwise the same
  /// as [openDrawing].
  void openInNewTab();

  /// Opens the drawing at [path], one of `woRecentFiles`.
  void openRecent(String path);
  void saveDrawing();
  void saveDrawingAs();

  /// Saves the drawing into its document and closes the window.
  void saveAndClose();
  void closeDrawing();

  /// Undoes what is being drawn, or the last step.
  void undo();

  /// The selected elements and the clipboard.
  void cut();
  void copy();
  void paste();
  void duplicate();
  void deleteSelection();
  void selectAll();

  /// Ends what is being drawn, selects nothing, or closes the group.
  void cancel();
  bool get canCancel;

  /// The tool of [state] has changed.
  void toolChanged();

  /// Gives the selection the properties of [WoSetStyle]; [state] has the new values for what is
  /// drawn next.
  void setStyle(Map<String, String?> properties);

  /// Gives the selection the line width and the dashes of [state].
  void setLine();

  /// Gives the selected texts the font of [state].
  void setTextFont();

  /// Lets the user choose the colour of the inside, or of the line, in a dialog.
  void chooseColour({required bool line});

  /// Whether a single text is selected, and lets the user change it.
  bool get hasText;
  void editText();

  /// Fills the selected shapes with [gradient], and lets the user choose one in a dialog.
  void setGradient(WoDrawingGradient gradient);
  void chooseGradient();

  /// Puts the selected elements into a group, or takes the selected groups apart if they
  /// [canUngroup].
  void groupSelection();
  void ungroupSelection();
  bool get canUngroup;

  /// Lets the user choose a file and writes the drawing into it as PDF.
  void exportPdf();

  /// What AI agents may do in this window, null for nothing.
  WoAccess? get agentAccess;
  void setAgentAccess(WoAccess? access);

  /// Turns the selection clockwise around its middle.
  void turn(double degrees);

  /// Lets the user set the size of the drawing.
  void chooseSize();

  /// Shows the drawing with [percent]; null: so that all of it is seen.
  void setZoom(int? percent);
}

/// The commands of a drawing window.
///
/// | Id | Does |
/// | --- | --- |
/// | `file.new`, `file.open`, `file.save`, `file.save_as`, `file.close` | the file (SVG) |
/// | `file.save_and_close` | puts the drawing into its document and goes back there |
/// | `file.open_in_tab`, `file.open_recent` | open a drawing in a new browser tab, or one of the last |
/// | `file.export_pdf` | writes the drawing as PDF |
/// | `file.agents_off`, `file.agents_read`, `file.agents_edit` | what AI agents may do in this window |
/// | `edit.undo`, `edit.redo` | the history of the drawing |
/// | `edit.cut`, `edit.copy`, `edit.paste`, `edit.delete` | the selected elements; on the clipboard they are the text of an SVG file |
/// | `edit.duplicate` | a copy beside the selected elements |
/// | `edit.select_all`, `edit.deselect` | the selection |
/// | `draw.select`, `draw.line`, `draw.rectangle`, `draw.ellipse`, `draw.path`, `draw.pencil`, `draw.text` | choose the tool |
/// | `draw.fill`, `draw.stroke` | the colour of the inside and of the line (`colour`: `#rrggbb` or `none`) |
/// | `draw.choose_fill`, `draw.choose_stroke` | the same in a dialog |
/// | `draw.gradient`, `draw.choose_gradient` | fills the selected shapes with a gradient (`kind`, `angle`, `stops`), and the same in a dialog |
/// | `draw.width` | the width of lines (`units` of the drawing) |
/// | `draw.dashes` | `kind`: a key of [woDrawDashes] |
/// | `draw.opacity` | the opacity of the selected elements (`percent`) |
/// | `draw.font`, `draw.font_size`, `draw.bold`, `draw.italic` | the font of texts |
/// | `draw.edit_text` | changes the selected text |
/// | `draw.front`, `draw.forward`, `draw.backward`, `draw.back` | the order of the selected elements |
/// | `draw.group`, `draw.ungroup` | groups |
/// | `draw.align_left`, `…_centre`, `…_right`, `…_top`, `…_middle`, `…_bottom` | lines the selected elements up; a single one with the drawing |
/// | `draw.distribute_across`, `draw.distribute_down` | equal gaps between three elements or more |
/// | `draw.turn_left`, `draw.turn_right` | turn the selected elements by 90 degrees |
/// | `draw.resize`, `draw.size` | the size of the drawing (`width`, `height`), and the same in a dialog |
/// | `view.zoom`, `view.zoom_in`, `view.zoom_out`, `view.zoom_100`, `view.fit_page` | the zoom (`percent`) |
///
/// Colours, lines and fonts are for the selected elements and for what is drawn next.
List<WoCommand<Object>> woCreateDrawCommands(WoDrawCommandHost host) {
  final WoDrawState state = host.state;
  bool isSelected() => host.selection.isNotEmpty;

  WoSimpleCommand user(String id, String label, void Function() execute,
          {String? icon, WoShortcut? shortcut, bool Function()? isEnabled}) =>
      WoSimpleCommand(
          id: id,
          use: WoCommandUse.user,
          label: label,
          icon: icon ?? id,
          shortcut: shortcut,
          execute: execute,
          isEnabled: isEnabled);

  WoSimpleCommand tool(String id, String label, WoDrawTool value, String key) => WoSimpleCommand(
      id: id,
      label: label,
      icon: id,
      shortcut: WoShortcut(key),
      execute: () {
        state.tool = value;
        host.toolChanged();
      },
      isChecked: () => state.tool == value);

  WoCommand<String> colour(String id, String label, void Function(String colour) set, String property) =>
      WoCommand<String>(
          id: id,
          label: label,
          icon: id,
          codec: const WoStringParamCodec('colour', description: 'CSS colour like #ff0000, or none'),
          execute: (String value) {
            final String colour = value == WoDrawState.none ? value : woDrawColour(value);
            set(colour);
            host.setStyle(<String, String?>{property: colour, '$property-opacity': null});
          });

  WoSimpleCommand order(String id, String label, WoDrawingOrder order) => WoSimpleCommand(
      id: id,
      label: label,
      icon: id,
      execute: () => host.history.apply(WoOrderElements(host.selection, order)),
      isEnabled: isSelected);

  WoSimpleCommand align(String id, String label, WoDrawingAlignment alignment) => WoSimpleCommand(
      id: id,
      label: label,
      icon: id,
      execute: () => host.history.apply(WoAlignElements(host.selection, alignment,
          within: host.selection.length == 1 ? host.history.drawing.viewBox : null)),
      isEnabled: isSelected);

  WoSimpleCommand distribute(String id, String label, {required bool vertical}) => WoSimpleCommand(
      id: id,
      label: label,
      icon: id,
      execute: () => host.history.apply(WoDistributeElements(host.selection, vertical: vertical)),
      isEnabled: () => host.selection.length > 2);

  bool hasShape() => host.selection
      .any((WoDrawingElement e) => e.kind == WoDrawingKind.shape || e.kind == WoDrawingKind.group);

  int zoomStep({required bool larger}) => larger
      ? woDrawZoomSteps.firstWhere((int z) => z > state.zoom, orElse: () => woDrawZoomSteps.last)
      : woDrawZoomSteps.lastWhere((int z) => z < state.zoom, orElse: () => woDrawZoomSteps.first);

  return <WoCommand<Object>>[
    user('file.new', woTrMark('New drawing'), host.newDrawing,
        shortcut: const WoShortcut('N', primary: true), isEnabled: () => !host.isEmbedded),
    user('file.open', woTrMark('Open'), host.openDrawing,
        shortcut: const WoShortcut('O', primary: true), isEnabled: () => !host.isEmbedded),
    user('file.open_in_tab', woTrMark('Open in a new tab'), host.openInNewTab,
        icon: 'file.open', isEnabled: () => !host.isEmbedded),
    WoCommand<String>(
        id: 'file.open_recent',
        use: WoCommandUse.user,
        label: woTrMark('Open recent'),
        icon: 'file.recent',
        codec: const WoStringParamCodec('path'),
        execute: host.openRecent,
        isEnabled: () => !host.isEmbedded),
    user('file.save', woTrMark('Save'), host.saveDrawing, shortcut: const WoShortcut('S', primary: true)),
    user('file.save_as', woTrMark('Save as'), host.saveDrawingAs,
        shortcut: const WoShortcut('S', primary: true, shift: true)),
    WoSimpleCommand(
        id: 'file.save_and_close',
        use: WoCommandUse.user,
        label: woTrMark('Save and close'),
        icon: 'file.save',
        execute: host.saveAndClose,
        isEnabled: () => host.isEmbedded),
    user('file.export_pdf', woTrMark('Export as PDF'), host.exportPdf, icon: 'file.export'),
    // (for the user alone: an agent must not give itself more rights)
    for (final (String id, String label, WoAccess? access) in <(String, String, WoAccess?)>[
      ('file.agents_off', woTrMark('No AI agents in this window'), null),
      ('file.agents_read', woTrMark('Let AI agents look at this drawing'), WoAccess.read),
      ('file.agents_edit', woTrMark('Let AI agents look at this drawing and change it'), WoAccess.edit),
    ])
      WoSimpleCommand(
          id: id,
          use: WoCommandUse.user,
          label: label,
          execute: () => host.setAgentAccess(access),
          isChecked: () => host.agentAccess == access,
          isEnabled: () => woAgentGate != null),
    user('file.close', woTrMark('Close'), host.closeDrawing, shortcut: const WoShortcut('W', primary: true)),
    WoSimpleCommand(
        id: 'edit.undo',
        label: woTrMark('Undo'),
        icon: 'edit.undo',
        shortcut: const WoShortcut('Z', primary: true),
        execute: host.undo,
        isEnabled: () => host.history.canUndo || host.history.isPreview),
    WoSimpleCommand(
        id: 'edit.redo',
        label: woTrMark('Redo'),
        icon: 'edit.redo',
        shortcut: const WoShortcut('Y', primary: true),
        execute: () => host.history.redo(),
        isEnabled: () => host.history.canRedo),
    user('edit.cut', woTrMark('Cut'), host.cut,
        shortcut: const WoShortcut('X', primary: true), isEnabled: isSelected),
    user('edit.copy', woTrMark('Copy'), host.copy,
        shortcut: const WoShortcut('C', primary: true), isEnabled: isSelected),
    user('edit.paste', woTrMark('Paste'), host.paste, shortcut: const WoShortcut('V', primary: true)),
    WoSimpleCommand(
        id: 'edit.duplicate',
        label: woTrMark('Duplicate'),
        icon: 'draw.duplicate',
        shortcut: const WoShortcut('D', primary: true),
        execute: host.duplicate,
        isEnabled: isSelected),
    WoSimpleCommand(
        id: 'edit.delete',
        label: woTrMark('Delete'),
        icon: 'edit.delete',
        shortcut: const WoShortcut('Delete'),
        execute: host.deleteSelection,
        isEnabled: isSelected),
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
        execute: host.cancel,
        isEnabled: () => host.canCancel),
    tool('draw.select', woTrMark('Select'), WoDrawTool.select, 'V'),
    tool('draw.line', woTrMark('Line'), WoDrawTool.line, 'L'),
    tool('draw.rectangle', woTrMark('Rectangle'), WoDrawTool.rectangle, 'R'),
    tool('draw.ellipse', woTrMark('Ellipse'), WoDrawTool.ellipse, 'E'),
    tool('draw.path', woTrMark('Path'), WoDrawTool.path, 'P'),
    tool('draw.pencil', woTrMark('Pencil'), WoDrawTool.pencil, 'F'),
    tool('draw.text', woTrMark('Text'), WoDrawTool.text, 'T'),
    colour('draw.fill', woTrMark('Fill'), (String c) => state.fill = c, 'fill'),
    colour('draw.stroke', woTrMark('Line colour'), (String c) => state.stroke = c, 'stroke'),
    user('draw.choose_fill', woTrMark('Fill'), () => host.chooseColour(line: false), icon: 'draw.fill'),
    user('draw.choose_stroke', woTrMark('Line colour'), () => host.chooseColour(line: true), icon: 'draw.stroke'),
    WoCommand<WoDrawingGradient>(
        id: 'draw.gradient',
        label: woTrMark('Gradient'),
        icon: 'draw.gradient',
        codec: const WoGradientParamCodec(),
        execute: host.setGradient,
        isEnabled: hasShape),
    user('draw.choose_gradient', woTrMark('Gradient ...'), host.chooseGradient,
        icon: 'draw.gradient', isEnabled: hasShape),
    WoCommand<double>(
        id: 'draw.width',
        label: woTrMark('Line width'),
        icon: 'paint.width',
        codec: const WoNumberParamCodec('units', description: 'Width of lines in units of the drawing'),
        execute: (double units) {
          state.lineWidth = units.clamp(0.1, 500);
          host.setLine();
        }),
    WoCommand<String>(
        id: 'draw.dashes',
        label: woTrMark('Dashes'),
        icon: 'draw.dashes',
        codec: WoStringParamCodec('kind', description: 'One of ${woDrawDashes.keys.join(', ')}'),
        execute: (String kind) {
          if (!woDrawDashes.containsKey(kind)) throw WoCommandException('"$kind" is no kind of dashes');
          state.dashes = kind;
          host.setLine();
        }),
    WoCommand<int>(
        id: 'draw.opacity',
        label: woTrMark('Opacity'),
        icon: 'draw.opacity',
        codec: const WoIntParamCodec('percent', description: 'The opacity of the selected elements, 0 to 100'),
        execute: (int percent) {
          state.opacity = percent.clamp(0, 100);
          host.setStyle(<String, String?>{'opacity': state.opacity == 100 ? null : woSvgNumber(state.opacity / 100)});
        },
        isEnabled: isSelected),
    WoCommand<String>(
        id: 'draw.font',
        label: woTrMark('Font'),
        icon: 'draw.text',
        codec: const WoStringParamCodec('name'),
        execute: (String name) {
          state.fontName = name.replaceAll(RegExp('[",\']'), '').trim();
          host.setTextFont();
        }),
    WoCommand<double>(
        id: 'draw.font_size',
        label: woTrMark('Font size'),
        icon: 'draw.text',
        codec: const WoNumberParamCodec('units', description: 'Size of the font in units of the drawing'),
        execute: (double units) {
          state.fontSize = units.clamp(1, 2000);
          host.setTextFont();
        }),
    WoSimpleCommand(
        id: 'draw.bold',
        label: woTrMark('Bold'),
        icon: 'font.bold',
        shortcut: const WoShortcut('B', primary: true),
        execute: () {
          state.bold = !state.bold;
          host.setTextFont();
        },
        isChecked: () => state.bold),
    WoSimpleCommand(
        id: 'draw.italic',
        label: woTrMark('Italic'),
        icon: 'font.italic',
        shortcut: const WoShortcut('I', primary: true),
        execute: () {
          state.italic = !state.italic;
          host.setTextFont();
        },
        isChecked: () => state.italic),
    user('draw.edit_text', woTrMark('Edit text'), host.editText, isEnabled: () => host.hasText),
    order('draw.front', woTrMark('To the front'), WoDrawingOrder.front),
    order('draw.forward', woTrMark('Forward'), WoDrawingOrder.forward),
    order('draw.backward', woTrMark('Backward'), WoDrawingOrder.backward),
    order('draw.back', woTrMark('To the back'), WoDrawingOrder.back),
    WoSimpleCommand(
        id: 'draw.group',
        label: woTrMark('Group'),
        icon: 'draw.group',
        shortcut: const WoShortcut('G', primary: true),
        execute: host.groupSelection,
        isEnabled: () => host.selection.length > 1),
    WoSimpleCommand(
        id: 'draw.ungroup',
        label: woTrMark('Ungroup'),
        icon: 'draw.ungroup',
        shortcut: const WoShortcut('G', primary: true, shift: true),
        execute: host.ungroupSelection,
        isEnabled: () => host.canUngroup),
    align('draw.align_left', woTrMark('Align left'), WoDrawingAlignment.left),
    align('draw.align_centre', woTrMark('Centre'), WoDrawingAlignment.centre),
    align('draw.align_right', woTrMark('Align right'), WoDrawingAlignment.right),
    align('draw.align_top', woTrMark('Align at the top'), WoDrawingAlignment.top),
    align('draw.align_middle', woTrMark('Align in the middle'), WoDrawingAlignment.middle),
    align('draw.align_bottom', woTrMark('Align at the bottom'), WoDrawingAlignment.bottom),
    distribute('draw.distribute_across', woTrMark('Equal gaps from left to right'), vertical: false),
    distribute('draw.distribute_down', woTrMark('Equal gaps from top to bottom'), vertical: true),
    WoSimpleCommand(
        id: 'draw.turn_left',
        label: woTrMark('Turn left'),
        icon: 'draw.turn_left',
        execute: () => host.turn(-90),
        isEnabled: isSelected),
    WoSimpleCommand(
        id: 'draw.turn_right',
        label: woTrMark('Turn right'),
        icon: 'draw.turn_right',
        execute: () => host.turn(90),
        isEnabled: isSelected),
    WoCommand<({double width, double height})>(
        id: 'draw.resize',
        label: woTrMark('Size of the drawing'),
        icon: 'draw.size',
        codec: const _SizeCodec(),
        execute: (({double width, double height}) size) =>
            host.history.apply(WoResizeDrawing(size.width.clamp(1, 20000), size.height.clamp(1, 20000)))),
    user('draw.size', woTrMark('Size of the drawing'), host.chooseSize),
    WoCommand<int>(
        id: 'view.zoom',
        label: woTrMark('Zoom'),
        icon: 'view.zoom_in',
        codec: const WoIntParamCodec('percent', description: 'Zoom in percent'),
        execute: host.setZoom),
    WoSimpleCommand(
        id: 'view.zoom_in',
        label: woTrMark('Zoom in'),
        icon: 'view.zoom_in',
        shortcut: const WoShortcut('Plus', primary: true),
        execute: () => host.setZoom(zoomStep(larger: true)),
        isEnabled: () => state.zoom < woDrawZoomSteps.last),
    WoSimpleCommand(
        id: 'view.zoom_out',
        label: woTrMark('Zoom out'),
        icon: 'view.zoom_out',
        shortcut: const WoShortcut('Minus', primary: true),
        execute: () => host.setZoom(zoomStep(larger: false)),
        isEnabled: () => state.zoom > woDrawZoomSteps.first),
    WoSimpleCommand(
        id: 'view.zoom_100',
        label: woTrMark('Zoom 100 %'),
        icon: 'view.zoom_100',
        shortcut: const WoShortcut('0', primary: true),
        execute: () => host.setZoom(100)),
    WoSimpleCommand(
        id: 'view.fit_page', label: woTrMark('Whole drawing'), icon: 'view.fit_page', execute: () => host.setZoom(null)),
  ];
}

class _SizeCodec extends WoParamCodec<({double width, double height})> {
  const _SizeCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('width', WoParamType.number, description: 'Width in units of the drawing'),
        WoParamSpec('height', WoParamType.number, description: 'Height in units of the drawing'),
      ];

  @override
  ({double width, double height}) decode(WoParamReader reader) =>
      (width: reader.number('width'), height: reader.number('height'));

  @override
  Map<String, Object?> encode(({double width, double height}) params) =>
      <String, Object?>{'width': params.width, 'height': params.height};
}

/// [colour] if it is of the form `#rrggbb`; throws a [WoCommandException] if not.
String woDrawColour(String colour) => RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(colour)
    ? colour.toLowerCase()
    : throw WoCommandException('"$colour" is not a colour like #ff0000');

/// The number in [text], which the user has typed; null if there is none.
double? woTypedNumber(String text) {
  final double? value = double.tryParse(text.replaceAll('%', '').replaceAll(',', '.').trim());
  return value != null && value.isFinite ? value : null;
}

/// Fonts offered: they come with the program or their like does.
const List<String> _fonts = <String>[
  'Arial', 'Calibri', 'Cambria', 'Courier New', 'Liberation Mono', 'Liberation Sans', 'Liberation Serif', //
  'Times New Roman',
];

const List<String> _fontSizes = <String>['8', '10', '12', '14', '16', '18', '24', '32', '48', '64', '96', '128'];

/// The ribbon of a drawing window.
List<WoRibbonTab> woDrawRibbonTabs(WoDrawState state, {bool isEmbedded = false}) {
  Map<String, Object?>? Function(String) number(String name) => (String text) {
        final double? value = woTypedNumber(text);
        return value == null ? null : <String, Object?>{name: value};
      };
  Map<String, Object?>? percent(String text) {
    final double? value = woTypedNumber(text);
    return value == null ? null : <String, Object?>{'percent': value.round()};
  }

  // (a click opens the dialog, the arrow the common colours)
  WoRibbonButton colour(String name, String nothing, String Function() value) => WoRibbonButton('draw.choose_$name',
      menu: <WoMenuEntry>[
        WoMenuEntry('draw.$name', label: nothing, params: const <String, Object?>{'colour': WoDrawState.none}),
        const WoMenuEntry.separator(),
        for (final (String label, String colour) in _colours)
          WoMenuEntry('draw.$name', label: label, params: <String, Object?>{'colour': colour}, colour: colour),
        const WoMenuEntry.separator(),
        WoMenuEntry('draw.choose_$name', label: woTrMark('More colours ...')),
        if (name == 'fill') const WoMenuEntry('draw.choose_gradient'),
      ],
      mainParams: () => const <String, Object?>{},
      colour: value);

  return <WoRibbonTab>[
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
          woTrMark('Tools'),
          const WoRibbonButtons(<WoRibbonButton>[
            WoRibbonButton('draw.select'),
            WoRibbonButton('draw.line'),
            WoRibbonButton('draw.rectangle'),
            WoRibbonButton('draw.ellipse'),
            WoRibbonButton('draw.path'),
            WoRibbonButton('draw.pencil'),
            WoRibbonButton('draw.text'),
          ]),
          icon: 'draw.select'),
      WoRibbonGroup(
          woTrMark('Colour'),
          WoRibbonButtons(<WoRibbonButton>[
            colour('fill', woTrMark('No fill'), () => state.fill),
            colour('stroke', woTrMark('No line'), () => state.stroke),
          ]),
          icon: 'draw.fill'),
      WoRibbonGroup(
          woTrMark('Line'),
          WoRibbonControls(<List<WoRibbonItem>>[
            <WoRibbonItem>[
              WoRibbonCombo('draw.width',
                  choices: <String>[for (final double w in woDrawWidths) woSvgNumber(w)],
                  value: () => _shown(state.lineWidth),
                  toParams: number('units'),
                  sizeText: '100.5',
                  hasLabel: true),
            ],
            <WoRibbonItem>[
              WoRibbonButton('draw.dashes', menu: <WoMenuEntry>[
                for (final (String kind, String label) in <(String, String)>[
                  ('solid', woTrMark('Solid')),
                  ('dashed', woTrMark('Dashed')),
                  ('dotted', woTrMark('Dotted')),
                  ('dash_dot', woTrMark('Dashes and dots')),
                ])
                  WoMenuEntry('draw.dashes',
                      label: label,
                      params: <String, Object?>{'kind': kind},
                      isChecked: () => state.dashes == kind),
              ]),
            ],
          ]),
          icon: 'paint.width'),
      WoRibbonGroup(
          woTrMark('Font'),
          WoRibbonControls(<List<WoRibbonItem>>[
            <WoRibbonItem>[
              WoRibbonCombo('draw.font',
                  choices: _fonts,
                  value: () => state.fontName,
                  toParams: (String text) => text.trim().isEmpty ? null : <String, Object?>{'name': text.trim()},
                  sizeText: 'Times New Roman'),
              WoRibbonCombo('draw.font_size',
                  choices: _fontSizes,
                  value: () => _shown(state.fontSize),
                  toParams: number('units'),
                  sizeText: '100.5'),
            ],
            const <WoRibbonItem>[
              WoRibbonButton('draw.bold'),
              WoRibbonButton('draw.italic'),
              WoRibbonButton('draw.edit_text'),
            ],
          ]),
          icon: 'draw.text'),
    ]),
    WoRibbonTab(woTrMark('Arrange'), <WoRibbonGroup>[
      WoRibbonGroup(
          woTrMark('Selection'),
          const WoRibbonButtons(<WoRibbonButton>[
            WoRibbonButton('edit.select_all'),
            WoRibbonButton('edit.duplicate'),
          ]),
          icon: 'paint.select_all'),
      WoRibbonGroup(
          woTrMark('Order'),
          const WoRibbonTools(<List<WoRibbonButton>>[
            <WoRibbonButton>[WoRibbonButton('draw.front'), WoRibbonButton('draw.forward')],
            <WoRibbonButton>[WoRibbonButton('draw.back'), WoRibbonButton('draw.backward')],
          ]),
          icon: 'draw.front'),
      WoRibbonGroup(
          woTrMark('Group'),
          const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('draw.group'), WoRibbonButton('draw.ungroup')]),
          icon: 'draw.group'),
      WoRibbonGroup(
          woTrMark('Align'),
          const WoRibbonTools(<List<WoRibbonButton>>[
            <WoRibbonButton>[
              WoRibbonButton('draw.align_left'),
              WoRibbonButton('draw.align_centre'),
              WoRibbonButton('draw.align_right'),
              WoRibbonButton('draw.distribute_across'),
            ],
            <WoRibbonButton>[
              WoRibbonButton('draw.align_top'),
              WoRibbonButton('draw.align_middle'),
              WoRibbonButton('draw.align_bottom'),
              WoRibbonButton('draw.distribute_down'),
            ],
          ]),
          icon: 'draw.align_left'),
      WoRibbonGroup(
          woTrMark('Turn'),
          const WoRibbonButtons(<WoRibbonButton>[
            WoRibbonButton('draw.turn_left'),
            WoRibbonButton('draw.turn_right'),
          ]),
          icon: 'draw.turn_right'),
      WoRibbonGroup(
          woTrMark('Opacity'),
          WoRibbonControls(<List<WoRibbonItem>>[
            <WoRibbonItem>[
              WoRibbonCombo('draw.opacity',
                  choices: <String>[for (int p = 100; p >= 10; p -= 10) '$p %'],
                  value: () => '${state.opacity} %',
                  toParams: percent,
                  sizeText: '100 %',
                  hasLabel: true),
            ],
          ]),
          icon: 'draw.opacity'),
      WoRibbonGroup(woTrMark('Drawing'), const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('draw.size')]),
          icon: 'draw.size'),
    ]),
    WoRibbonTab(woTrMark('View'), <WoRibbonGroup>[
      WoRibbonGroup(
          woTrMark('Zoom'),
          WoRibbonControls(<List<WoRibbonItem>>[
            <WoRibbonItem>[
              WoRibbonCombo('view.zoom',
                  choices: <String>[for (final int z in woDrawZoomSteps) '$z %'],
                  value: () => '${state.zoom} %',
                  toParams: percent,
                  sizeText: '1600 %'),
              const WoRibbonButton('view.zoom_out'),
              const WoRibbonButton('view.zoom_in'),
            ],
            const <WoRibbonItem>[WoRibbonButton('view.fit_page'), WoRibbonButton('view.zoom_100')],
          ]),
          icon: 'view.zoom_in'),
    ]),
  ];
}

// [value] with two decimals at most
String _shown(double value) => woSvgNumber((value * 100).round() / 100);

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
