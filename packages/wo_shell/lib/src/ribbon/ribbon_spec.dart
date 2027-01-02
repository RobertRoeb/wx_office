// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Description of the ribbon as data: tabs, groups and the controls in them,
// each bound to a command. WxMainRibbon builds the WxRibbonBar from it.

import 'package:wx_dart/wx_dart.dart';

/// An entry of a dropdown menu or a gallery: executes [command] with
/// [params] (JSON, as for the MCP server).
class WoMenuEntry {
  /// Creates an entry; without [label] the label of the command is shown.
  const WoMenuEntry(this.command, {this.label, this.params = const <String, Object?>{}, this.colour, this.isChecked});

  /// A separator line.
  const WoMenuEntry.separator()
      : command = '',
        label = null,
        params = const <String, Object?>{},
        isChecked = null,
        colour = null;

  /// The command id; empty for a separator.
  final String command;

  /// English label, marked with woTrMark(); null for the command's label.
  final String? label;

  /// Parameters of the command.
  final Map<String, Object?> params;

  /// A colour (CSS syntax) shown as swatch in front of the label, or null.
  final String? colour;

  /// Whether the entry has a check mark, for one of several choices; null if
  /// it never has one.
  final bool Function()? isChecked;

  /// Whether this entry is a separator.
  bool get isSeparator => command.isEmpty;
}

/// A control inside a group.
sealed class WoRibbonItem {
  const WoRibbonItem();
}

/// A button bound to [command].
///
/// - A toggle command gives a toggle button.
/// - With [menu] and without [mainParams] it is a dropdown button: a click
///   shows the menu.
/// - With [menu] and [mainParams] it is a split button: the main part
///   executes the command with [mainParams], the arrow shows the menu.
/// - [colour] makes it a colour button: the colour bar of its icon shows the
///   current colour.
class WoRibbonButton extends WoRibbonItem {
  /// Creates a button.
  const WoRibbonButton(this.command, {this.menu = const <WoMenuEntry>[], this.mainParams, this.colour});

  /// The command id.
  final String command;

  /// Entries of the dropdown menu.
  final List<WoMenuEntry> menu;

  /// Parameters of the main part of a split button.
  final Map<String, Object?> Function()? mainParams;

  /// The current colour of a colour button.
  final String Function()? colour;
}

/// An editable combo box bound to [command].
class WoRibbonCombo extends WoRibbonItem {
  /// Creates a combo box with [choices], wide enough for [sizeText]. The
  /// ribbon stretches a control that is alone in its group: show its label.
  const WoRibbonCombo(this.command,
      {required this.choices,
      required this.value,
      required this.toParams,
      required this.sizeText,
      this.hasLabel = false});

  /// The command id.
  final String command;

  /// The entries of the list (not translated: font names, numbers).
  final List<String> choices;

  /// The current value shown.
  final String Function() value;

  /// Converts the text of the combo box to the parameters of the command;
  /// returns null for invalid input.
  final Map<String, Object?>? Function(String text) toParams;

  /// The longest text the combo box shows in full: its width follows from
  /// it (`WxWindow.getSizeFromText`), in desktop and in touch mode.
  final String sizeText;

  /// Whether the label of the command is shown in front of it.
  final bool hasLabel;
}

/// A spin control for a length in centimetres, with the icon and label of
/// its command.
class WoRibbonSpin extends WoRibbonItem {
  /// Creates the spin control.
  const WoRibbonSpin(this.command, {required this.valueCm, required this.toParams});

  /// The command id.
  final String command;

  /// The current value in centimetres.
  final double Function() valueCm;

  /// Converts centimetres to the parameters of the command.
  final Map<String, Object?> Function(double cm) toParams;
}

/// A check box showing and toggling a toggle command.
class WoRibbonCheck extends WoRibbonItem {
  /// Creates the check box.
  const WoRibbonCheck(this.command);

  /// The command id (a toggle).
  final String command;
}

/// How the controls of a group are arranged.
sealed class WoRibbonBlock {
  const WoRibbonBlock();
}

/// Small icon buttons in a WxRibbonToolBar, [groups] separated by gaps and
/// distributed over [rows] rows.
class WoRibbonTools extends WoRibbonBlock {
  /// Creates the tool bar.
  const WoRibbonTools(this.groups, {this.rows = 2});

  /// The groups of buttons.
  final List<List<WoRibbonButton>> groups;

  /// Number of rows.
  final int rows;
}

/// Buttons with labels in a WxRibbonButtonBar: large icons above the label,
/// or small icons beside the label if [small].
class WoRibbonButtons extends WoRibbonBlock {
  /// Creates the button bar.
  const WoRibbonButtons(this.buttons, {this.small = false});

  /// The buttons.
  final List<WoRibbonButton> buttons;

  /// Small icons with the label beside them, three buttons per column.
  final bool small;
}

/// Rows of controls (combo boxes, spin controls, check boxes and buttons),
/// placed by WxMainRibbon itself. Consecutive buttons form a tool bar.
class WoRibbonControls extends WoRibbonBlock {
  /// Creates the rows; with [columns] the controls of all rows are aligned
  /// in columns (for rows with the same kind of controls).
  const WoRibbonControls(this.rows, {this.columns = false});

  /// The rows, top to bottom.
  final List<List<WoRibbonItem>> rows;

  /// Whether the controls are aligned in columns.
  final bool columns;
}

/// A gallery of previews; a click executes the entry. Its extension button
/// shows all entries in a popup.
class WoRibbonGalleryBlock extends WoRibbonBlock {
  /// Creates the gallery.
  const WoRibbonGalleryBlock(this.entries, {required this.selected, this.preview, this.version, this.columns = 4});

  /// The entries.
  final List<WoMenuEntry> entries;

  /// The parameter `name` of the selected entry.
  final String Function() selected;

  /// Draws the preview of an entry (all in the same size, see
  /// `wxPreviewBitmap`); null for the previews of paragraph styles.
  final WxBitmapBundle Function(WoMenuEntry entry)? preview;

  /// What the previews show; they are drawn again when it is another value
  /// (null: they stay as they are).
  final Object? Function()? version;

  /// The number of entries in a row of the popup.
  final int columns;
}

/// A group of controls with a label below (a WxRibbonPanel).
class WoRibbonGroup {
  /// Creates the group.
  const WoRibbonGroup(this.label, this.block, {this.icon});

  /// English label, marked with woTrMark().
  final String label;

  /// The controls.
  final WoRibbonBlock block;

  /// Icon of the minimised group; null for the first icon of the block.
  final String? icon;
}

/// A tab of the ribbon (a WxRibbonPage).
class WoRibbonTab {
  /// Creates the tab.
  const WoRibbonTab(this.label, this.groups, {this.isShown});

  /// English label, marked with woTrMark().
  final String label;

  /// The groups, left to right.
  final List<WoRibbonGroup> groups;

  /// Whether the tab is shown now, for a contextual tab (such as Table,
  /// while the caret is in a table); null: always.
  final bool Function()? isShown;
}
