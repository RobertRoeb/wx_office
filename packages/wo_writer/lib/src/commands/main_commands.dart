// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands of a main window (one document).
//
// Every control of the ribbon, the backstage, the status bar and every
// keyboard shortcut executes one of these commands. Commands whose function
// needs the document model and is not there yet only report that they are
// not implemented yet.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

import '../agents/agent_link.dart';
import 'editor_state.dart';
import 'table_edits.dart' show WoTablePart;
import 'text_edits.dart' show WoBreakKind;

/// What the commands need from the window.
abstract interface class WoMainCommandHost {
  /// The state the commands change.
  WoEditorState get state;

  /// Shows [text] in the status bar, in touch mode in an info bar that
  /// disappears again.
  void showMessage(String text);

  /// Asks what AI agents may do in this window.
  void showAgents();

  /// What agents may do in this window, null if they may not work in it.
  WoAccess? get agentAccess;

  /// Sets [agentAccess].
  void setAgentAccess(WoAccess? access);

  /// Shows a new empty document: in a new window, a new browser tab or in
  /// place of the current one, depending on the window model. With
  /// [inWindow] always in place of the current one.
  void newDocument({bool inWindow = false});

  /// Closes the current document: closes the window, or shows a new empty
  /// document in it, depending on the window model.
  void closeDocument();

  /// Asks for a .docx file and shows it: with the file chooser of the
  /// system ([otherPlaces] false) or in the documents folder, the storage
  /// of the browser or a cloud service ([otherPlaces] true).
  void openDocument({bool otherPlaces = false});

  /// Lets the user open a file in a new browser tab (wxDart Web);
  /// otherwise the same as [openDocument].
  void openInNewTab();

  /// Opens the document at [path], one of `woRecentFiles`.
  void openRecent(String path);

  /// Saves the document to its file, or asks for one if it has none.
  void saveDocument();

  /// Asks for a new file and saves the document to it, with the file
  /// chooser of the system or in other places (see [openDocument]).
  void saveDocumentAs({bool otherPlaces = false});

  /// Asks for a .pdf file and writes the pages of the document to it, with
  /// the file chooser of the system or in other places (see
  /// [openDocument]).
  void exportPdf({bool otherPlaces = false});

  /// Whether an export runs; only one does at a time.
  bool get isExporting;

  /// Switches the appearance: `light`, `dark` or `system`.
  void setTheme(String mode);

  /// Applies the view state (status bar, ribbon, zoom, margin marks) to the window.
  void applyView();

  /// The zoom in percent at which the document view shows the pages as
  /// [fit] says.
  int fitZoom(WoZoomFit fit);

  /// Selects the whole document.
  void selectAll();

  /// Whether there is something to undo.
  bool get canUndo;

  /// Whether there is something to do again.
  bool get canRedo;

  /// Undoes the last change of the document.
  void undo();

  /// Does the last undone change again.
  void redo();

  /// Backspace: deletes the selection or the character before the caret.
  void deleteBackward();

  /// Delete: deletes the selection or the character after the caret.
  void deleteForward();

  /// Enter: replaces the selection by a paragraph end.
  void newParagraph();

  /// Option/Ctrl+Backspace: deletes the selection or back to the start of
  /// the word.
  void deleteWordBackward();

  /// Option/Ctrl+Delete: deletes the selection or to the end of the word.
  void deleteWordForward();

  /// Typing: replaces the selection by [text].
  void insertText(String text);

  /// Opens the row to find text, or to find and [replace] it.
  void find({bool replace = false});

  /// Selects the next place where the text was found, or the previous one.
  void findNext({bool back = false});

  /// Goes to the start of [page] (from 1).
  void goToPage(int page);

  /// Asks for a page and goes to it.
  void askForPage();

  /// Whether text is selected (for Cut and Copy).
  bool get hasSelection;

  /// Cut: puts the selected text on the clipboard and deletes it.
  void cut();

  /// Copy: puts the selected text on the clipboard.
  void copy();

  /// Paste: replaces the selection by the text on the clipboard (read
  /// asynchronously).
  void paste();

  /// Inserts the text on the clipboard without its formatting.
  void pasteText();

  /// Begins a comment on the selected text.
  void addComment();

  /// Goes to the next or the previous comment.
  void nextComment({bool back = false});

  /// Marks the selected comment as resolved, or opens it again.
  void resolveComment();

  /// Deletes the selected comment.
  void deleteComment();

  /// Shows or hides the pane with the comments.
  void toggleComments();

  /// Whether changes of the document are recorded.
  bool get isTracking;

  /// Switches the recording of changes on or off.
  void setTracking(bool value);

  /// Selects the next or the previous tracked change.
  void nextChange({bool back = false});

  /// Accepts or rejects the tracked change at the caret and goes to the next
  /// one, those of the selected text, or [all] of the document.
  void resolveChanges({required bool accept, bool all = false});

  /// Shows or hides the pane with the chat with an agent.
  void toggleAgentPanel();

  /// Inserts a footnote or endnote behind the selection and goes to its text.
  void insertNote(WoNoteKind kind);

  /// Gives the selected picture, the table of the caret or its paragraph a
  /// caption, [above] it or below (if not given: above a table).
  void insertCaption({required String label, String text = '', bool? above});

  /// Asks for what [insertCaption] gets.
  void showCaptionDialog();

  /// Puts the numbers of all captions right.
  void updateCaptions();

  /// Goes to the next footnote or endnote, or from a note back to the text.
  void goToNotes();

  /// Asks for the text and the target of a link and makes the selected text
  /// one, or changes the link at the caret.
  void editLink();

  /// Makes the selected text a link to [url], or inserts one.
  void setLink(String url);

  /// Goes where the link at the caret leads: opens the address in the
  /// browser, or shows the place in the document.
  void openLink();

  /// Removes the links in the selection or at the caret; their text stays.
  void removeLink();

  /// Asks for an image file and inserts it at the caret.
  void insertPictureFromFile();

  /// Opens a new drawing in the drawing program (`woEditDrawing`); it gets to the caret when it is
  /// saved there. Only if [canDraw].
  void insertDrawing();

  /// Whether there is a drawing program.
  bool get canDraw;

  /// Whether a picture alone is selected that [editPicture] can open.
  bool get isPictureSelected;

  /// Opens the image of the selected picture in the paint program, or its SVG drawing in the
  /// drawing program, which puts
  /// it back when it is saved.
  void editPicture();

  /// Whether a picture alone is selected that [wrapPicture] can change.
  bool get canPlacePicture;

  /// Puts the selected picture into the line, or lets it float with the text
  /// around it: [mode] is one of [woPictureWraps].
  void wrapPicture(String mode);

  /// Attaches the selected picture, which floats, to the text or with [toPage]
  /// to the page; it stays where it is.
  void attachPicture({required bool toPage});

  /// Moves the selected picture, which floats: its corner to [x], [y] in twips
  /// from that of the page, on the page with the index [page] or its own.
  void movePicture(int x, int y, {int? page});

  /// Aligns the selected picture, which floats, with the margins of the page:
  /// `left`, `center`, `right`, `top`, `middle` or `bottom`.
  void alignPicture(String to);

  /// Puts the selected picture, which floats, in front of ([forward]) or behind
  /// the next object, or with [all] all of them.
  void orderPicture({required bool forward, required bool all});

  /// Gives the selected picture another size, in twips; with [x] and [y]
  /// (from the corner of its page) also another place, if it floats.
  void resizePicture(int width, int height, {int? x, int? y});

  /// Sets the space between the selected picture, which floats, and the text
  /// around it (twips), and on which sides of it there is text; null for what
  /// stays.
  void setPictureDistance({int? left, int? top, int? right, int? bottom, WoWrapSide? side});

  /// Asks for what [setPictureDistance] sets.
  void showPictureDistance();

  /// Character formatting: gives the selected text [format]; with nothing
  /// selected, the text typed next.
  void formatCharacters(WoCharacterFormat format);

  /// Paragraph formatting: gives the paragraphs of the selection
  /// [settings].
  void formatParagraphs(WoParagraphSettings settings);

  /// Drag and drop: moves the selected text to the place it was dropped
  /// (the view's drop target), or copies it with [copy].
  void dropText({required bool copy});

  /// Drag and drop from another window or program: inserts what the view has
  /// received at the place it was dropped.
  void dropData();

  /// The style gallery: gives the paragraphs of the selection the
  /// paragraph style named [name].
  void setParagraphStyle(String name);

  /// Bullets and Numbering: puts the paragraphs of the selection into a
  /// list of [kind], or takes them out if they are in one.
  void toggleList(WoListKind kind);

  /// Page setup: gives the sections of the selection [setup] (paper size,
  /// orientation, margins).
  void setPageSetup(WoPageSetup setup);

  /// Margins → Custom margins: asks for the margins.
  void customMargins();

  /// Columns: gives the sections of the selection, or the selected text,
  /// [count] columns.
  void setColumns(int count);

  /// Breaks: replaces the selection by a break; Blank page: by two page
  /// breaks.
  void insertBreak(WoBreakKind kind, {bool blankPage = false});

  /// Goes to the header, or the [footer], of the page of the caret; creates
  /// it if there is none.
  void editHeaderFooter({required bool footer});

  /// Goes back from a header or footer to the text.
  void closeHeaderFooter();

  /// Empties the header, or the [footer], of the page of the caret.
  void removeHeaderFooter({required bool footer});

  /// Puts the page number into the header, or the [footer], of the page of
  /// the caret: [alignment] `left`, `center` or `right`.
  void insertPageNumber({required bool footer, required String alignment});

  /// Replaces the selection in a header or footer by a field with
  /// [instruction] (`PAGE`, `NUMPAGES`).
  void insertPageField(String instruction);

  /// Different first page, for the section of the page of the caret.
  void setTitlePage(bool value);

  /// Different odd and even pages, for the document.
  void setEvenPages(bool value);

  /// Whether the header or footer of the caret is that of the section before.
  void setLinkedToPrevious(bool value);

  /// Inserts a table at the caret.
  void insertTable({required int rows, required int columns});

  /// Table → Insert table: asks for the size, then inserts it.
  void insertTableOfSize();

  /// Inserts a table of contents at the caret, in the place of the one it is
  /// in.
  void insertTableOfContents({int levels = 3, bool title = true, bool pageNumbers = true, bool links = true});

  /// Table of contents → Custom: asks for the options, then inserts it.
  void insertCustomTableOfContents();

  /// Updates the table of contents of the caret, or all of them.
  void updateTableOfContents({bool numbersOnly = false});

  /// Removes the table of contents of the caret, or the first one.
  void removeTableOfContents();

  /// Lists the selected paragraphs in tables of contents at [level], 0: not.
  void setTocLevel(int level);

  /// Changes the table of the caret, or of the selected cells.
  void editTable(WoTableAction action);

  /// Splits the cell of the caret.
  void splitCell({required int rows, required int columns});

  /// Split cell: asks for the numbers of rows and columns.
  void splitCellInto();

  /// Gives the selected cells (that of the caret) [settings].
  void formatCells(WoCellSettings settings);

  /// Formats the table of the caret: its style, the parts of the style it
  /// uses, whether the header row is repeated on every page.
  void formatTable({String? style, WoTableLook? look, bool? repeatHeader});

  /// Gives the columns of a table the widths that the user has dragged
  /// their borders to (the view's `columnWidths`).
  void setColumnWidths();

  /// Tab in a table ([back]: Shift+Tab): selects the text of the next cell;
  /// after the last one it adds a row.
  void nextCell({bool back = false});

  /// Selects a part of the table of the caret.
  void selectInTable(WoTablePart part);
}

/// The margins of the Margins menu, in twips (top, bottom, left, right),
/// as in Word.
const Map<String, (int, int, int, int)> woMarginPresets = <String, (int, int, int, int)>{
  'normal': (1440, 1440, 1440, 1440),
  'narrow': (720, 720, 720, 720),
  'moderate': (1440, 1440, 1080, 1080),
  'wide': (1440, 1440, 2880, 2880),
};

/// The paper sizes of the Size menu, in twips (portrait: width, height).
const Map<String, (int, int)> woPaperSizes = <String, (int, int)>{
  'A4': (11906, 16838),
  'A5': (8391, 11906),
  'A3': (16838, 23811),
  'Letter': (12240, 15840),
  'Legal': (12240, 20160),
  'Executive': (10440, 15120),
};

/// The font sizes that grow and shrink step through, in points (as Word).
const List<double> woFontSizeSteps = <double>[8, 9, 10, 10.5, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72];

/// The next font size after [points] for Grow font ([grow]) or Shrink
/// font: the next step, by 10 points above 72, by 1 point below 8.
double woNextFontSize(double points, {required bool grow}) {
  if (grow) {
    for (final double step in woFontSizeSteps) {
      if (step > points) return step;
    }
    return ((points / 10).floor() * 10 + 10).clamp(1, 1638).toDouble();
  }
  for (final double step in woFontSizeSteps.reversed) {
    if (step < points) return step;
  }
  return (points.ceil() - 1).clamp(1, 1638).toDouble();
}

/// The colour of a run (`RRGGBB`, `auto`) for a CSS colour `#rrggbb` of
/// the colour menus, or `none`.
String woRunColour(String css) => css == 'none' ? 'auto' : css.replaceFirst('#', '').toUpperCase();

/// The highlight colours of Word by their CSS colours (a highlight is one
/// of these names, not any colour).
const Map<String, String> woHighlightNames = <String, String>{
  '#ffff00': 'yellow', '#00ff00': 'green', '#00ffff': 'cyan', '#ff00ff': 'magenta', //
  '#0000ff': 'blue', '#ff0000': 'red', '#000080': 'darkBlue', '#008080': 'darkCyan',
  '#008000': 'darkGreen', '#800080': 'darkMagenta', '#800000': 'darkRed', '#808000': 'darkYellow',
  '#808080': 'darkGray', '#c0c0c0': 'lightGray', '#000000': 'black', '#ffffff': 'white',
};

/// Parameters of `insert.table`.
typedef WoTableSize = ({int rows, int columns});

/// Codec of [WoTableSize].
class WoTableSizeCodec extends WoParamCodec<WoTableSize> {
  /// Creates the codec.
  const WoTableSizeCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('rows', WoParamType.integer, description: 'Number of rows'),
        WoParamSpec('columns', WoParamType.integer, description: 'Number of columns'),
      ];

  @override
  WoTableSize decode(WoParamReader reader) => (rows: reader.integer('rows'), columns: reader.integer('columns'));

  @override
  Map<String, Object?> encode(WoTableSize params) =>
      <String, Object?>{'rows': params.rows, 'columns': params.columns};
}

/// Parameters of `references.caption`; without a label a dialog asks for them.
typedef WoCaptionParams = ({String? label, String? text, bool? above});

/// JSON form of [WoCaptionParams].
class WoCaptionCodec extends WoParamCodec<WoCaptionParams> {
  /// Creates the codec.
  const WoCaptionCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('label', WoParamType.string, required: false, description: 'Figure, Table, …; without it a dialog asks'),
        WoParamSpec('text', WoParamType.string, required: false),
        WoParamSpec('above', WoParamType.boolean, required: false, description: 'Above it; if left out only for a table'),
      ];

  @override
  WoCaptionParams decode(WoParamReader reader) => (
        label: reader.optionalString('label'),
        text: reader.optionalString('text'),
        above: reader.optionalBoolean('above'),
      );

  @override
  Map<String, Object?> encode(WoCaptionParams params) => <String, Object?>{
        if (params.label != null) 'label': params.label,
        if (params.text != null) 'text': params.text,
        if (params.above != null) 'above': params.above,
      };
}

/// Where a page may end in or beside a paragraph (`para.flow`): name and
/// label, as in Word.
final List<(String, String)> woParagraphFlows = <(String, String)>[
  ('keep_with_next', woTrMark('Keep with next paragraph')),
  ('keep_lines', woTrMark('Keep lines together')),
  ('page_break_before', woTrMark('Page break before')),
  ('widow_control', woTrMark('Widow control')),
];

/// The ways a picture can stand in the text, for `layout.wrap_text`.
final List<(String, String)> woPictureWraps = <(String, String)>[
  ('inline', woTrMark('In line with text')),
  ('square', woTrMark('Square')),
  ('top_bottom', woTrMark('Top and bottom')),
  ('behind', woTrMark('Behind text')),
  ('front', woTrMark('In front of text')),
];

/// Where a picture can be aligned, for `layout.align`: first the horizontal
/// ones.
final List<(String, String)> woPictureAligns = <(String, String)>[
  ('left', woTrMark('Left')),
  ('center', woTrMark('Center')),
  ('right', woTrMark('Right')),
  ('top', woTrMark('Top')),
  ('middle', woTrMark('Middle')),
  ('bottom', woTrMark('Bottom')),
];

/// The parameters of `picture.move`: a place in points from the corner of the
/// page, and the number of the page, null for the same one.
typedef WoPictureTarget = ({double x, double y, int? page});

/// JSON form of [WoPictureTarget].
class WoPictureTargetCodec extends WoParamCodec<WoPictureTarget> {
  /// Creates the codec.
  const WoPictureTargetCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('x', WoParamType.number, description: 'Left edge in points from the left edge of the page'),
        WoParamSpec('y', WoParamType.number, description: 'Top edge in points from the top edge of the page'),
        WoParamSpec('page', WoParamType.integer, required: false, minimum: 1, description: 'Another page, from 1'),
      ];

  @override
  WoPictureTarget decode(WoParamReader reader) =>
      (x: reader.number('x'), y: reader.number('y'), page: reader.optionalInteger('page'));

  @override
  Map<String, Object?> encode(WoPictureTarget params) =>
      <String, Object?>{'x': params.x, 'y': params.y, if (params.page != null) 'page': params.page};
}

/// The parameters of `picture.resize` in points: a size, and a place on the
/// page or null.
typedef WoPictureSize = ({double width, double height, double? x, double? y});

/// JSON form of [WoPictureSize].
class WoPictureSizeCodec extends WoParamCodec<WoPictureSize> {
  /// Creates the codec.
  const WoPictureSizeCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('width', WoParamType.number, minimum: 1, maximum: 1584, description: 'Width in points'),
        WoParamSpec('height', WoParamType.number, minimum: 1, maximum: 1584, description: 'Height in points'),
        WoParamSpec('x', WoParamType.number, required: false, description: 'New left edge on the page, for a floating picture'),
        WoParamSpec('y', WoParamType.number, required: false, description: 'New top edge on the page, for a floating picture'),
      ];

  @override
  WoPictureSize decode(WoParamReader reader) => (
        width: reader.number('width'),
        height: reader.number('height'),
        x: reader.optionalNumber('x'),
        y: reader.optionalNumber('y'),
      );

  @override
  Map<String, Object?> encode(WoPictureSize params) => <String, Object?>{
        'width': params.width,
        'height': params.height,
        if (params.x != null) 'x': params.x,
        if (params.y != null) 'y': params.y,
      };
}

/// The parameters of `picture.distance`, null for what stays.
typedef WoPictureDistance = ({double? left, double? top, double? right, double? bottom, WoWrapSide? side});

/// JSON form of [WoPictureDistance].
class WoPictureDistanceCodec extends WoParamCodec<WoPictureDistance> {
  /// Creates the codec.
  const WoPictureDistanceCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('left', WoParamType.number, required: false, minimum: 0, maximum: 1584, description: 'In points'),
        WoParamSpec('top', WoParamType.number, required: false, minimum: 0, maximum: 1584),
        WoParamSpec('right', WoParamType.number, required: false, minimum: 0, maximum: 1584),
        WoParamSpec('bottom', WoParamType.number, required: false, minimum: 0, maximum: 1584),
        WoParamSpec('side', WoParamType.string,
            required: false, values: <String>['both', 'left', 'right', 'largest'], description: 'Where there is text beside it'),
      ];

  @override
  WoPictureDistance decode(WoParamReader reader) => (
        left: reader.optionalNumber('left'),
        top: reader.optionalNumber('top'),
        right: reader.optionalNumber('right'),
        bottom: reader.optionalNumber('bottom'),
        side: WoWrapSide.values.asNameMap()[reader.optionalString('side')],
      );

  @override
  Map<String, Object?> encode(WoPictureDistance params) => <String, Object?>{
        if (params.left != null) 'left': params.left,
        if (params.top != null) 'top': params.top,
        if (params.right != null) 'right': params.right,
        if (params.bottom != null) 'bottom': params.bottom,
        if (params.side != null) 'side': params.side!.name,
      };
}

/// The zoom steps of zoom in and zoom out, in percent.
const List<int> woZoomSteps = <int>[25, 50, 75, 100, 125, 150, 175, 200, 300, 400, 500];

/// The smallest zoom in percent (fit page in a small window may go below
/// the first step), as in Word.
const int woZoomMin = 10;

/// The largest zoom in percent.
const int woZoomMax = 500;

/// Creates all commands of a main window, with the shortcuts of macOS if
/// [mac].
List<WoCommand<Object>> woCreateMainCommands(WoMainCommandHost host, {bool mac = false}) =>
    _MainCommandFactory(host, mac: mac).create();

class _MainCommandFactory {
  _MainCommandFactory(this.host, {required this.mac});

  final WoMainCommandHost host;
  final bool mac;
  WoEditorState get state => host.state;

  void _notImplemented(String label) =>
      host.showMessage(woTr('Not implemented yet: {command}', args: <String, String>{'command': woTr(label)}));

  /// A command that is not implemented yet.
  WoSimpleCommand todo(String id, String label, {String? icon, WoShortcut? shortcut, bool enabled = true}) =>
      WoSimpleCommand(
          id: id,
          label: label,
          icon: icon,
          shortcut: shortcut,
          use: WoCommandUse.notImplemented,
          execute: () => _notImplemented(label),
          isEnabled: enabled ? null : () => false);

  /// A command with a string parameter that is not implemented yet.
  WoCommand<String> todoString(String id, String label, String param, {String? icon}) => WoCommand<String>(
      id: id,
      label: label,
      icon: icon,
      codec: WoStringParamCodec(param),
      use: WoCommandUse.notImplemented,
      execute: (String value) => _notImplemented(label));

  // Grow and shrink font: from the size of the selection; nothing when it
  // is mixed.
  void _stepFontSize({required bool grow}) {
    if (state.fontSize <= 0) return;
    host.formatCharacters(WoCharacterFormat(fontSize: (woNextFontSize(state.fontSize, grow: grow) * 2).round()));
  }

  /// A toggle: [set] gets the new value (the opposite of [get]).
  WoSimpleCommand toggle(String id, String label, bool Function() get, void Function(bool) set,
          {String? icon, WoShortcut? shortcut, bool applyView = false}) =>
      WoSimpleCommand(
          id: id,
          label: label,
          icon: icon,
          shortcut: shortcut,
          execute: () {
            set(!get());
            if (applyView) {
              host.applyView();
            }
          },
          isChecked: get);

  WoSimpleCommand align(String id, String label, WoAlignment alignment, String icon, String key) => WoSimpleCommand(
      id: id,
      label: label,
      icon: icon,
      shortcut: WoShortcut(key, primary: true),
      // as in Word: a second Ctrl+E (R, J) goes back to left aligned
      execute: () => host.formatParagraphs(WoParagraphSettings(
          alignment: switch (state.alignment == alignment ? WoAlignment.left : alignment) {
        WoAlignment.left => 'left',
        WoAlignment.center => 'center',
        WoAlignment.right => 'right',
        WoAlignment.justify => 'both',
      })),
      isChecked: () => state.alignment == alignment);

  WoCommand<String> colour(String id, String label, String icon, void Function(String) set) => WoCommand<String>(
      id: id,
      label: label,
      icon: icon,
      codec: const WoStringParamCodec('colour', description: 'CSS colour like #ff0000, or "none"'),
      execute: set);

  WoCommand<int> twips(String id, String label, String icon, void Function(int) set) => WoCommand<int>(
      id: id,
      label: label,
      icon: icon,
      codec: const WoIntParamCodec('twips', description: 'Length in twips (1/1440 inch)'),
      execute: set);

  WoSimpleCommand table(String id, String label, WoTableAction action, String icon) => WoSimpleCommand(
      id: id, label: label, icon: icon, execute: () => host.editTable(action), isEnabled: () => state.inTable);

  WoSimpleCommand cellAlign(String id, String label, String alignment, String icon) => WoSimpleCommand(
      id: id,
      label: label,
      icon: icon,
      execute: () => host.formatCells(WoCellSettings(verticalAlignment: alignment)),
      isChecked: () => state.inTable && state.cellAlignment == alignment,
      isEnabled: () => state.inTable);

  // A part of the table style that the table uses or not.
  WoSimpleCommand look(String id, String label, bool Function(WoTableLook l) get, WoTableLook Function(WoTableLook l, bool on) set) =>
      WoSimpleCommand(
          id: id,
          label: label,
          execute: () => host.formatTable(look: set(state.tableLook, !get(state.tableLook))),
          isChecked: () => state.inTable && get(state.tableLook),
          isEnabled: () => state.inTable);

  void setZoom(int percent, {WoZoomFit fit = WoZoomFit.none}) {
    state.zoomFit = fit;
    state.zoom = percent.clamp(woZoomMin, woZoomMax);
    host.applyView();
  }

  /// Fit width or whole page: the zoom then follows the size of the view.
  WoSimpleCommand fit(String id, String label, WoZoomFit fit, String icon) => WoSimpleCommand(
      id: id,
      label: label,
      icon: icon,
      execute: () => setZoom(host.fitZoom(fit), fit: fit),
      isChecked: () => state.zoomFit == fit);

  List<WoCommand<Object>> create() => <WoCommand<Object>>[
        // ---- File ----
        WoSimpleCommand(
            id: 'file.new',
            use: WoCommandUse.user,
            label: woTrMark('New document'),
            icon: 'file.new',
            shortcut: const WoShortcut('N', primary: true),
            execute: host.newDocument),
        WoSimpleCommand(
            id: 'file.new_in_window',
            use: WoCommandUse.user,
            label: woTrMark('New document in this window'),
            icon: 'file.new',
            execute: () => host.newDocument(inWindow: true)),
        todoString('file.new_from_template', woTrMark('New from template'), 'template', icon: 'file.template'),
        WoSimpleCommand(
            id: 'file.open',
            use: WoCommandUse.user,
            label: woTrMark('Open'),
            icon: 'file.open',
            shortcut: const WoShortcut('O', primary: true),
            execute: host.openDocument),
        WoSimpleCommand(
            id: 'file.open_other_places',
            use: WoCommandUse.user,
            label: woTrMark('Open from other places'),
            icon: 'file.open',
            execute: () => host.openDocument(otherPlaces: true)),
        WoSimpleCommand(
            id: 'file.open_in_tab',
            use: WoCommandUse.user,
            label: woTrMark('Open in a new tab'),
            icon: 'file.open',
            execute: host.openInNewTab),
        WoCommand<String>(
            id: 'file.open_recent',
            use: WoCommandUse.user,
            label: woTrMark('Open recent'),
            icon: 'file.recent',
            codec: const WoStringParamCodec('path'),
            execute: host.openRecent),
        WoSimpleCommand(
            id: 'file.save',
            use: WoCommandUse.user,
            label: woTrMark('Save'),
            icon: 'file.save',
            shortcut: const WoShortcut('S', primary: true),
            execute: host.saveDocument),
        WoSimpleCommand(
            id: 'file.save_as',
            use: WoCommandUse.user,
            label: woTrMark('Save as'),
            icon: 'file.save_as',
            shortcut: const WoShortcut('S', primary: true, shift: true),
            execute: host.saveDocumentAs),
        WoSimpleCommand(
            id: 'file.save_other_places',
            use: WoCommandUse.user,
            label: woTrMark('Save to other places'),
            icon: 'file.save_as',
            execute: () => host.saveDocumentAs(otherPlaces: true)),
        WoSimpleCommand(
            id: 'file.export_pdf',
            use: WoCommandUse.user,
            label: woTrMark('Export as PDF'),
            icon: 'file.export',
            execute: host.exportPdf,
            isEnabled: () => !host.isExporting),
        WoSimpleCommand(
            id: 'file.export_pdf_other_places',
            use: WoCommandUse.user,
            label: woTrMark('Export to other places'),
            icon: 'file.export',
            execute: () => host.exportPdf(otherPlaces: true),
            isEnabled: () => !host.isExporting),
        todo('file.print', woTrMark('Print'), icon: 'file.print', shortcut: const WoShortcut('P', primary: true)),
        WoSimpleCommand(
            id: 'file.agents',
            use: WoCommandUse.user,
            label: woTrMark('AI agents'),
            icon: 'file.agents',
            execute: host.showAgents,
            isEnabled: () => woAgentLink.isPossible),
        // (for the user alone: an agent must not give itself more rights)
        for (final (String id, String label, WoAccess? access) in <(String, String, WoAccess?)>[
          ('file.agents_off', woTrMark('No AI agents in this window'), null),
          ('file.agents_read', woTrMark('Let AI agents read this document'), WoAccess.read),
          ('file.agents_edit', woTrMark('Let AI agents read and change this document'), WoAccess.edit),
        ])
          WoSimpleCommand(
              id: id,
              use: WoCommandUse.user,
              label: label,
              execute: () => host.setAgentAccess(access),
              isChecked: () => host.agentAccess == access,
              isEnabled: () => woAgentLink.isPossible),
        WoSimpleCommand(
            id: 'file.close',
            use: WoCommandUse.user,
            label: woTrMark('Close'),
            icon: 'file.close',
            shortcut: const WoShortcut('W', primary: true),
            execute: host.closeDocument),

        // ---- Edit ----
        WoSimpleCommand(
            id: 'edit.undo',
            label: woTrMark('Undo'),
            icon: 'edit.undo',
            shortcut: const WoShortcut('Z', primary: true),
            execute: host.undo,
            isEnabled: () => host.canUndo),
        WoSimpleCommand(
            id: 'edit.redo',
            label: woTrMark('Redo'),
            icon: 'edit.redo',
            shortcut: const WoShortcut('Y', primary: true),
            execute: host.redo,
            isEnabled: () => host.canRedo),
        // the editing keys of the document view (no shortcut: they would
        // take the keys from the text fields of the ribbon)
        WoSimpleCommand(
            id: 'edit.delete_backward',
            label: woTrMark('Delete previous character'),
            execute: host.deleteBackward),
        WoSimpleCommand(
            id: 'edit.delete_forward',
            label: woTrMark('Delete next character'),
            execute: host.deleteForward),
        WoSimpleCommand(
            id: 'edit.new_paragraph',
            label: woTrMark('New paragraph'),
            execute: host.newParagraph),
        WoSimpleCommand(
            id: 'edit.delete_word_backward',
            label: woTrMark('Delete previous word'),
            execute: host.deleteWordBackward),
        WoSimpleCommand(
            id: 'edit.delete_word_forward',
            label: woTrMark('Delete next word'),
            execute: host.deleteWordForward),
        WoCommand<String>(
            id: 'edit.insert_text',
            label: woTrMark('Insert text'),
            codec: const WoStringParamCodec('text',
                description: 'The text that replaces the selection (\t tab, \n line break, \f page break)'),
            execute: host.insertText),
        WoCommand<String>(
            id: 'edit.drop_text',
            use: WoCommandUse.user,
            label: woTrMark('Move text'),
            codec: const WoStringParamCodec('mode',
                description: 'move or copy the selected text to where it was dropped in the view'),
            execute: (String mode) => host.dropText(copy: mode == 'copy')),
        WoSimpleCommand(
            id: 'edit.drop_data',
            use: WoCommandUse.user,
            label: woTrMark('Insert text'),
            execute: host.dropData),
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
        // always enabled: the clipboard can only be read asynchronously
        // in wxDart Web and Flutter (as in Word for the web)
        WoSimpleCommand(
            id: 'edit.paste',
            use: WoCommandUse.user,
            label: woTrMark('Paste'),
            icon: 'edit.paste',
            shortcut: const WoShortcut('V', primary: true),
            execute: host.paste),
        WoSimpleCommand(
            id: 'edit.paste_text',
            use: WoCommandUse.user,
            label: woTrMark('Paste text only'),
            shortcut: const WoShortcut('V', primary: true, shift: true),
            execute: host.pasteText),
        toggle('edit.format_painter', woTrMark('Format painter'), () => state.formatPainter,
            (bool v) => state.formatPainter = v,
            icon: 'edit.format_painter'),
        WoSimpleCommand(
            id: 'edit.find',
            use: WoCommandUse.user,
            label: woTrMark('Find'),
            icon: 'edit.find',
            shortcut: const WoShortcut('F', primary: true),
            execute: () => host.find()),
        WoSimpleCommand(
            id: 'edit.replace',
            use: WoCommandUse.user,
            label: woTrMark('Replace'),
            icon: 'edit.replace',
            // (Cmd+H hides the application on macOS)
            shortcut: WoShortcut('H', primary: true, shift: mac),
            execute: () => host.find(replace: true)),
        WoSimpleCommand(
            id: 'edit.find_next',
            use: WoCommandUse.user,
            label: woTrMark('Find next'),
            icon: 'edit.find_next',
            shortcut: mac ? const WoShortcut('G', primary: true) : const WoShortcut('F3'),
            execute: () => host.findNext()),
        WoSimpleCommand(
            id: 'edit.find_previous',
            use: WoCommandUse.user,
            label: woTrMark('Find previous'),
            icon: 'edit.find_previous',
            shortcut: mac ? const WoShortcut('G', primary: true, shift: true) : const WoShortcut('F3', shift: true),
            execute: () => host.findNext(back: true)),
        WoSimpleCommand(
            id: 'edit.select_all',
            label: woTrMark('Select all'),
            icon: 'edit.select',
            shortcut: const WoShortcut('A', primary: true),
            execute: host.selectAll),

        // ---- Character formatting ----
        WoCommand<String>(
            id: 'format.font_name',
            label: woTrMark('Font'),
            codec: const WoStringParamCodec('name', description: 'Font family'),
            execute: (String name) => host.formatCharacters(WoCharacterFormat(font: name))),
        WoCommand<double>(
            id: 'format.font_size',
            label: woTrMark('Font size'),
            codec: const WoNumberParamCodec('points', description: 'Font size in points'),
            execute: (double points) =>
                host.formatCharacters(WoCharacterFormat(fontSize: (points.clamp(1, 1638) * 2).round()))),
        WoSimpleCommand(
            id: 'format.grow_font',
            label: woTrMark('Grow font'),
            icon: 'font.grow',
            execute: () => _stepFontSize(grow: true)),
        WoSimpleCommand(
            id: 'format.shrink_font',
            label: woTrMark('Shrink font'),
            icon: 'font.shrink',
            execute: () => _stepFontSize(grow: false)),
        todoString('format.change_case', woTrMark('Change case'), 'mode', icon: 'font.change_case'),
        toggle('format.bold', woTrMark('Bold'), () => state.bold,
            (bool v) => host.formatCharacters(WoCharacterFormat(bold: v)),
            icon: 'font.bold', shortcut: const WoShortcut('B', primary: true)),
        toggle('format.italic', woTrMark('Italic'), () => state.italic,
            (bool v) => host.formatCharacters(WoCharacterFormat(italic: v)),
            icon: 'font.italic', shortcut: const WoShortcut('I', primary: true)),
        toggle('format.underline', woTrMark('Underline'), () => state.underline,
            (bool v) => host.formatCharacters(WoCharacterFormat(underline: v ? 'single' : 'none')),
            icon: 'font.underline', shortcut: const WoShortcut('U', primary: true)),
        toggle('format.strikethrough', woTrMark('Strikethrough'), () => state.strikethrough,
            (bool v) => host.formatCharacters(WoCharacterFormat(strike: v)),
            icon: 'font.strikethrough'),
        toggle('format.superscript', woTrMark('Superscript'), () => state.superscript,
            (bool v) => host.formatCharacters(WoCharacterFormat(verticalAlign: v ? 'superscript' : 'baseline')),
            icon: 'font.superscript'),
        toggle('format.subscript', woTrMark('Subscript'), () => state.subscript,
            (bool v) => host.formatCharacters(WoCharacterFormat(verticalAlign: v ? 'subscript' : 'baseline')),
            icon: 'font.subscript'),
        colour('format.highlight', woTrMark('Highlight colour'), 'font.highlight', (String c) {
          final String? name = c == 'none' ? 'none' : woHighlightNames[c.toLowerCase()];
          if (name == null) {
            host.showMessage(woTr('This colour cannot be a highlight.'));
            return;
          }
          if (c != 'none') state.highlightColour = c;
          host.formatCharacters(WoCharacterFormat(highlight: name));
        }),
        colour('format.font_color', woTrMark('Font colour'), 'font.font_color', (String c) {
          if (c != 'none') state.fontColour = c;
          host.formatCharacters(WoCharacterFormat(color: woRunColour(c)));
        }),
        WoSimpleCommand(
            id: 'format.clear',
            label: woTrMark('Clear formatting'),
            icon: 'font.clear',
            shortcut: const WoShortcut('Space', primary: true),
            // the character formatting of the ribbon (font and size stay;
            // Word also takes away the rest of the direct formatting)
            execute: () => host.formatCharacters(const WoCharacterFormat(
                bold: false,
                italic: false,
                strike: false,
                underline: 'none',
                verticalAlign: 'baseline',
                color: 'auto',
                highlight: 'none'))),
        WoCommand<String>(
            id: 'format.style',
            label: woTrMark('Style'),
            codec: const WoStringParamCodec('name', description: 'Name of the paragraph style'),
            execute: host.setParagraphStyle),

        // ---- Paragraph ----
        WoSimpleCommand(
            id: 'para.bullets',
            label: woTrMark('Bullets'),
            icon: 'paragraph.bullets',
            execute: () => host.toggleList(WoListKind.bullet),
            isChecked: () => state.bullets),
        WoSimpleCommand(
            id: 'para.numbering',
            label: woTrMark('Numbering'),
            icon: 'paragraph.numbering',
            execute: () => host.toggleList(WoListKind.number),
            isChecked: () => state.numbering),
        todoString('para.multilevel', woTrMark('Multilevel list'), 'style', icon: 'paragraph.multilevel'),
        WoSimpleCommand(
            id: 'para.decrease_indent',
            label: woTrMark('Decrease indent'),
            icon: 'paragraph.decrease_indent',
            execute: () => host.formatParagraphs(const WoParagraphSettings(indentSteps: -1))),
        WoSimpleCommand(
            id: 'para.increase_indent',
            label: woTrMark('Increase indent'),
            icon: 'paragraph.increase_indent',
            execute: () => host.formatParagraphs(const WoParagraphSettings(indentSteps: 1))),
        WoCommand<double>(
            id: 'para.line_spacing',
            label: woTrMark('Line spacing'),
            icon: 'paragraph.line_spacing',
            codec: const WoNumberParamCodec('lines', description: 'Line spacing in lines'),
            execute: (double lines) => host.formatParagraphs(
                WoParagraphSettings(lineSpacing: (lines.clamp(0.06, 132) * 240).round(), lineRule: 'auto'))),
        align('para.align_left', woTrMark('Align left'), WoAlignment.left, 'paragraph.align_left', 'L'),
        align('para.align_center', woTrMark('Center'), WoAlignment.center, 'paragraph.align_center', 'E'),
        align('para.align_right', woTrMark('Align right'), WoAlignment.right, 'paragraph.align_right', 'R'),
        align('para.justify', woTrMark('Justify'), WoAlignment.justify, 'paragraph.justify', 'J'),
        colour('para.shading', woTrMark('Shading'), 'paragraph.shading', (String c) {
          if (c != 'none') state.shadingColour = c;
          host.formatParagraphs(WoParagraphSettings(shading: c == 'none' ? 'none' : woRunColour(c)));
        }),
        WoCommand<String>(
            id: 'para.borders',
            label: woTrMark('Borders'),
            icon: 'paragraph.borders',
            codec: const WoStringParamCodec('kind', description: 'none, all, outside, top, bottom, left or right'),
            execute: (String kind) {
              final WoParagraphEdges? borders = WoParagraphEdges.values.asNameMap()[kind];
              if (borders != null) host.formatParagraphs(WoParagraphSettings(borders: borders));
            }),
        twips('para.indent_left', woTrMark('Left indent'), 'layout.indent_left',
            (int t) => host.formatParagraphs(WoParagraphSettings(indentLeft: t.clamp(-31680, 31680)))),
        twips('para.indent_right', woTrMark('Right indent'), 'layout.indent_right',
            (int t) => host.formatParagraphs(WoParagraphSettings(indentRight: t.clamp(-31680, 31680)))),
        twips('para.space_before', woTrMark('Spacing before'), 'layout.space_before',
            (int t) => host.formatParagraphs(WoParagraphSettings(spaceBefore: t.clamp(0, 31680)))),
        twips('para.space_after', woTrMark('Spacing after'), 'layout.space_after',
            (int t) => host.formatParagraphs(WoParagraphSettings(spaceAfter: t.clamp(0, 31680)))),
        WoCommand<String>(
            id: 'para.flow',
            label: woTrMark('Line and page breaks'),
            icon: 'paragraph.flow',
            codec: WoStringParamCodec('setting',
                description: 'What to turn on or off: ${woParagraphFlows.map(((String, String) f) => f.$1).join(', ')}'),
            execute: (String setting) {
              final bool on = !state.paragraphFlow.contains(setting);
              final WoParagraphSettings? settings = switch (setting) {
                'keep_with_next' => WoParagraphSettings(keepWithNext: on),
                'keep_lines' => WoParagraphSettings(keepLines: on),
                'page_break_before' => WoParagraphSettings(pageBreakBefore: on),
                'widow_control' => WoParagraphSettings(widowControl: on),
                _ => null,
              };
              if (settings == null) {
                throw WoCommandException('para.flow: there is no setting "$setting"', WoCommandError.invalidParameters);
              }
              host.formatParagraphs(settings);
            }),

        // ---- Insert ----
        WoSimpleCommand(
            id: 'insert.blank_page',
            label: woTrMark('Blank page'),
            icon: 'insert.blank_page',
            execute: () => host.insertBreak(WoBreakKind.page, blankPage: true),
            isEnabled: () => !state.inTable && state.inBody),
        WoCommand<String>(
            id: 'insert.break',
            label: woTrMark('Breaks'),
            icon: 'insert.breaks',
            codec: const WoStringParamCodec('kind', description: 'page, column, section_next_page or section_continuous'),
            execute: (String name) {
              for (final WoBreakKind kind in WoBreakKind.values) {
                if (kind.name == name) host.insertBreak(kind);
              }
            },
            isEnabled: () => !state.inTable && state.inBody),
        WoCommand<WoTableSize>(
            id: 'insert.table',
            label: woTrMark('Table'),
            icon: 'insert.table',
            codec: const WoTableSizeCodec(),
            execute: (WoTableSize size) => host.insertTable(rows: size.rows, columns: size.columns)),
        WoSimpleCommand(
            id: 'insert.table_size',
            use: WoCommandUse.user,
            label: woTrMark('Insert table …'),
            icon: 'insert.table',
            execute: host.insertTableOfSize),
        WoCommand<String>(
            id: 'insert.picture',
            use: WoCommandUse.user,
            label: woTrMark('Picture'),
            icon: 'insert.picture',
            codec: const WoStringParamCodec('source', description: 'file; url is not implemented yet'),
            execute: (String source) =>
                source == 'file' ? host.insertPictureFromFile() : _notImplemented(woTrMark('Picture'))),
        WoSimpleCommand(
            id: 'insert.drawing',
            use: WoCommandUse.user,
            label: woTrMark('Drawing'),
            icon: 'draw.drawing',
            execute: host.insertDrawing,
            isEnabled: () => host.canDraw),
        WoSimpleCommand(
            id: 'picture.edit',
            use: WoCommandUse.user,
            label: woTrMark('Edit picture'),
            icon: 'insert.edit_picture',
            execute: host.editPicture,
            isEnabled: () => host.isPictureSelected),
        todoString('insert.shape', woTrMark('Shape'), 'kind', icon: 'insert.shape'),
        todoString('insert.chart', woTrMark('Chart'), 'kind', icon: 'insert.chart'),
        WoSimpleCommand(
            id: 'insert.link',
            use: WoCommandUse.user,
            label: woTrMark('Link'),
            icon: 'insert.link',
            shortcut: const WoShortcut('K', primary: true),
            execute: host.editLink),
        WoCommand<String>(
            id: 'insert.link_to',
            label: woTrMark('Link'),
            icon: 'insert.link',
            codec: const WoStringParamCodec('url', description: 'address the selected text links to'),
            execute: host.setLink),
        WoSimpleCommand(
            id: 'link.open',
            use: WoCommandUse.user,
            label: woTrMark('Open link'),
            execute: host.openLink,
            isEnabled: () => state.inLink),
        WoSimpleCommand(
            id: 'link.remove',
            label: woTrMark('Remove link'),
            icon: 'insert.unlink',
            execute: host.removeLink,
            isEnabled: () => state.inLink),
        WoCommand<String>(
            id: 'insert.header_footer',
            label: woTrMark('Header & footer'),
            icon: 'insert.header_footer',
            codec: const WoStringParamCodec('part', description: 'header, footer, remove_header or remove_footer'),
            execute: (String part) {
              switch (part) {
                case 'header' || 'footer':
                  host.editHeaderFooter(footer: part == 'footer');
                case 'remove_header' || 'remove_footer':
                  host.removeHeaderFooter(footer: part == 'remove_footer');
              }
            }),
        WoCommand<String>(
            id: 'insert.page_number',
            label: woTrMark('Page number'),
            icon: 'insert.page_number',
            codec: const WoStringParamCodec('position',
                description: 'top_ or bottom_ with left, center or right; or current'),
            execute: (String position) {
              if (position == 'current') {
                if (state.inHeaderFooter) {
                  host.insertPageField('PAGE');
                } else {
                  host.showMessage(woTr('Page numbers go into a header or footer.'));
                }
                return;
              }
              final List<String> parts = position.split('_');
              if (parts.length != 2 || !const <String>{'left', 'center', 'right'}.contains(parts[1])) return;
              host.insertPageNumber(footer: parts[0] == 'bottom', alignment: parts[1]);
            }),
        todo('insert.text_box', woTrMark('Text box'), icon: 'insert.text_box'),
        todo('insert.text_art', woTrMark('Text Art'), icon: 'insert.text_art'),
        todoString('insert.drop_cap', woTrMark('Drop cap'), 'kind', icon: 'insert.drop_cap'),
        todo('insert.date_time', woTrMark('Date & time'), icon: 'insert.date_time'),
        todo('insert.text_from_file', woTrMark('Text from file'), icon: 'insert.text_from_file'),
        todo('insert.field', woTrMark('Field'), icon: 'insert.field'),
        todoString('insert.symbol', woTrMark('Symbol'), 'char', icon: 'insert.symbol'),

        // ---- References ----
        WoCommand<String>(
            id: 'references.toc',
            label: woTrMark('Table of contents'),
            icon: 'references.toc',
            codec: const WoStringParamCodec('kind', description: 'title, plain, custom or remove'),
            execute: (String kind) {
              switch (kind) {
                case 'title' || 'plain':
                  host.insertTableOfContents(title: kind == 'title');
                case 'custom':
                  host.insertCustomTableOfContents();
                case 'remove':
                  host.removeTableOfContents();
              }
            },
            isEnabled: () => state.inBody),
        WoCommand<int>(
            id: 'references.toc_level',
            label: woTrMark('Add text'),
            icon: 'references.toc_level',
            codec: const WoIntParamCodec('level', description: '1 to 3, or 0 for no entry'),
            execute: (int level) => host.setTocLevel(level.clamp(0, 3)),
            isEnabled: () => state.inBody),
        WoCommand<String>(
            id: 'references.toc_update',
            label: woTrMark('Update'),
            icon: 'references.toc_update',
            codec: const WoStringParamCodec('what', description: 'all or numbers'),
            execute: (String what) => host.updateTableOfContents(numbersOnly: what == 'numbers')),
        WoSimpleCommand(
            id: 'references.footnote',
            label: woTrMark('Footnote'),
            icon: 'references.footnote',
            shortcut: const WoShortcut('F', primary: true, alt: true),
            execute: () => host.insertNote(WoNoteKind.footnote),
            isEnabled: () => state.inBody),
        WoSimpleCommand(
            id: 'references.endnote',
            label: woTrMark('Endnote'),
            icon: 'references.endnote',
            shortcut: const WoShortcut('D', primary: true, alt: true),
            execute: () => host.insertNote(WoNoteKind.endnote),
            isEnabled: () => state.inBody),
        WoSimpleCommand(
            id: 'references.show_notes',
            label: woTrMark('Go to note'),
            icon: 'references.show_notes',
            execute: host.goToNotes,
            isChecked: () => state.inNote,
            isEnabled: () => !state.inHeaderFooter),
        WoCommand<WoCaptionParams>(
            id: 'references.caption',
            label: woTrMark('Caption'),
            icon: 'references.caption',
            codec: const WoCaptionCodec(),
            execute: (WoCaptionParams caption) {
              final String? label = caption.label;
              if (label == null) {
                host.showCaptionDialog();
              } else {
                host.insertCaption(label: label, text: caption.text ?? '', above: caption.above);
              }
            },
            isEnabled: () => !state.inHeaderFooter && !state.inNote),
        WoSimpleCommand(
            id: 'references.captions_update',
            label: woTrMark('Update numbers'),
            icon: 'references.captions_update',
            execute: host.updateCaptions),

        // ---- Comments ----
        WoSimpleCommand(
            id: 'insert.comment',
            use: WoCommandUse.user,
            label: woTrMark('Comment'),
            icon: 'insert.comment',
            shortcut: const WoShortcut('M', primary: true, alt: true),
            execute: host.addComment,
            isEnabled: () => state.inBody),
        WoSimpleCommand(
            id: 'review.previous',
            label: woTrMark('Previous comment'),
            icon: 'review.previous',
            execute: () => host.nextComment(back: true),
            isEnabled: () => state.hasComments),
        WoSimpleCommand(
            id: 'review.next',
            label: woTrMark('Next comment'),
            icon: 'review.next',
            execute: host.nextComment,
            isEnabled: () => state.hasComments),
        WoSimpleCommand(
            id: 'review.resolve',
            label: woTrMark('Resolve'),
            icon: 'review.resolve',
            execute: host.resolveComment,
            isChecked: () => state.commentResolved,
            isEnabled: () => state.commentSelected),
        WoSimpleCommand(
            id: 'review.delete',
            label: woTrMark('Delete comment'),
            icon: 'review.delete',
            execute: host.deleteComment,
            isEnabled: () => state.commentSelected),
        WoSimpleCommand(
            id: 'review.pane',
            label: woTrMark('Show comments'),
            icon: 'review.pane',
            execute: host.toggleComments,
            isChecked: () => state.rightPanel),

        // ---- Tracked changes ----
        toggle('review.track_changes', woTrMark('Track changes'), () => host.isTracking, host.setTracking,
            icon: 'review.track_changes', shortcut: const WoShortcut('E', primary: true, shift: true)),
        toggle('review.show_changes', woTrMark('Show changes'), () => state.trackedChanges,
            (bool v) => state.trackedChanges = v,
            icon: 'review.show_changes', applyView: true),
        WoSimpleCommand(
            id: 'review.previous_change',
            label: woTrMark('Previous change'),
            icon: 'review.previous_change',
            execute: () => host.nextChange(back: true),
            isEnabled: () => state.hasChanges),
        WoSimpleCommand(
            id: 'review.next_change',
            label: woTrMark('Next change'),
            icon: 'review.next_change',
            execute: host.nextChange,
            isEnabled: () => state.hasChanges),
        for (final (String id, String label, bool accept, bool all) in <(String, String, bool, bool)>[
          ('accept_change', woTrMark('Accept change'), true, false),
          ('reject_change', woTrMark('Reject change'), false, false),
          ('accept_all_changes', woTrMark('Accept all changes'), true, true),
          ('reject_all_changes', woTrMark('Reject all changes'), false, true),
        ])
          WoSimpleCommand(
              id: 'review.$id',
              label: label,
              icon: 'review.$id',
              execute: () => host.resolveChanges(accept: accept, all: all),
              isEnabled: () => all ? state.hasChanges : state.changeSelected),

        // ---- Header and footer ----
        WoSimpleCommand(
            id: 'header.page_count',
            label: woTrMark('Number of pages'),
            icon: 'insert.field',
            execute: () => host.insertPageField('NUMPAGES'),
            isEnabled: () => state.inHeaderFooter),
        toggle('header.first_page', woTrMark('Different first page'), () => state.titlePage, host.setTitlePage),
        toggle('header.even_pages', woTrMark('Different odd and even pages'), () => state.evenPages, host.setEvenPages),
        WoSimpleCommand(
            id: 'header.link_to_previous',
            label: woTrMark('Link to previous'),
            execute: () => host.setLinkedToPrevious(!state.linkedToPrevious),
            isChecked: () => state.linkedToPrevious,
            isEnabled: () => state.inHeaderFooter && state.hasPreviousSection),
        twips('header.header_distance', woTrMark('Header from top'), 'layout.space_before',
            (int t) => host.setPageSetup(WoPageSetup(headerDistance: t.clamp(0, 31680)))),
        twips('header.footer_distance', woTrMark('Footer from bottom'), 'layout.space_after',
            (int t) => host.setPageSetup(WoPageSetup(footerDistance: t.clamp(0, 31680)))),
        WoSimpleCommand(
            id: 'header.close',
            label: woTrMark('Close header & footer'),
            icon: 'file.close',
            execute: host.closeHeaderFooter,
            isEnabled: () => state.inHeaderFooter),

        // ---- Table ----
        table('table.insert_row_above', woTrMark('Insert row above'), WoTableAction.insertRowsAbove, 'table.row_above'),
        table('table.insert_row_below', woTrMark('Insert row below'), WoTableAction.insertRowsBelow, 'table.row_below'),
        table('table.insert_column_left', woTrMark('Insert column left'), WoTableAction.insertColumnsLeft,
            'table.column_left'),
        table('table.insert_column_right', woTrMark('Insert column right'), WoTableAction.insertColumnsRight,
            'table.column_right'),
        table('table.delete_rows', woTrMark('Delete rows'), WoTableAction.deleteRows, 'table.delete'),
        table('table.delete_columns', woTrMark('Delete columns'), WoTableAction.deleteColumns, 'table.delete'),
        table('table.delete', woTrMark('Delete table'), WoTableAction.deleteTable, 'table.delete'),
        WoSimpleCommand(
            id: 'table.merge_cells',
            label: woTrMark('Merge cells'),
            icon: 'table.merge',
            execute: () => host.editTable(WoTableAction.mergeCells),
            isEnabled: () => state.severalCells),
        WoCommand<WoTableSize>(
            id: 'table.split_cell',
            label: woTrMark('Split cell'),
            icon: 'table.split',
            codec: const WoTableSizeCodec(),
            execute: (WoTableSize size) => host.splitCell(rows: size.rows, columns: size.columns),
            isEnabled: () => state.inTable && !state.severalCells),
        WoSimpleCommand(
            id: 'table.split_cell_into',
            use: WoCommandUse.user,
            label: woTrMark('Split cell …'),
            icon: 'table.split',
            execute: host.splitCellInto,
            isEnabled: () => state.inTable && !state.severalCells),
        table('table.distribute_columns', woTrMark('Distribute columns'), WoTableAction.distributeColumns,
            'table.distribute'),
        WoCommand<String>(
            id: 'table.shading',
            label: woTrMark('Cell colour'),
            icon: 'paragraph.shading',
            codec: const WoStringParamCodec('colour', description: 'CSS colour like #ff0000, or "none"'),
            execute: (String c) {
              if (c != 'none') state.cellColour = c;
              host.formatCells(WoCellSettings(shading: c == 'none' ? 'none' : woRunColour(c)));
            },
            isEnabled: () => state.inTable),
        WoCommand<String>(
            id: 'table.borders',
            label: woTrMark('Cell borders'),
            icon: 'paragraph.borders',
            codec: const WoStringParamCodec('kind', description: 'none, all, outside, inside, top, bottom, left or right'),
            execute: (String kind) {
              final WoCellBorders? borders = WoCellBorders.values.asNameMap()[kind];
              if (borders != null) host.formatCells(WoCellSettings(borders: borders));
            },
            isEnabled: () => state.inTable),
        WoCommand<String>(
            id: 'table.style',
            label: woTrMark('Table style'),
            icon: 'insert.table',
            codec: const WoStringParamCodec('name', description: 'name as in Word, e.g. "Grid Table 4 Accent 1"'),
            execute: (String name) => host.formatTable(style: name),
            isEnabled: () => state.inTable),
        look('table.header_row', woTrMark('Header row'), (WoTableLook l) => l.firstRow,
            (WoTableLook l, bool on) => l.copyWith(firstRow: on)),
        look('table.total_row', woTrMark('Total row'), (WoTableLook l) => l.lastRow,
            (WoTableLook l, bool on) => l.copyWith(lastRow: on)),
        look('table.banded_rows', woTrMark('Banded rows'), (WoTableLook l) => l.horizontalBands,
            (WoTableLook l, bool on) => l.copyWith(horizontalBands: on)),
        look('table.first_column', woTrMark('First column'), (WoTableLook l) => l.firstColumn,
            (WoTableLook l, bool on) => l.copyWith(firstColumn: on)),
        look('table.last_column', woTrMark('Last column'), (WoTableLook l) => l.lastColumn,
            (WoTableLook l, bool on) => l.copyWith(lastColumn: on)),
        look('table.banded_columns', woTrMark('Banded columns'), (WoTableLook l) => l.verticalBands,
            (WoTableLook l, bool on) => l.copyWith(verticalBands: on)),
        WoSimpleCommand(
            id: 'table.repeat_header',
            label: woTrMark('Repeat header row'),
            execute: () => host.formatTable(repeatHeader: !state.repeatHeader),
            isChecked: () => state.inTable && state.repeatHeader,
            isEnabled: () => state.inTable),
        cellAlign('table.align_top', woTrMark('Align top'), 'top', 'table.align_top'),
        cellAlign('table.align_middle', woTrMark('Align middle'), 'center', 'table.align_middle'),
        cellAlign('table.align_bottom', woTrMark('Align bottom'), 'bottom', 'table.align_bottom'),
        WoCommand<String>(
            id: 'table.select',
            label: woTrMark('Select'),
            icon: 'table.select',
            codec: const WoStringParamCodec('part', description: 'cell, row, column or table'),
            execute: (String name) {
              final WoTablePart? part = WoTablePart.values.asNameMap()[name];
              if (part != null) host.selectInTable(part);
            },
            isEnabled: () => state.inTable),
        // the keys and the mouse of the document view
        WoSimpleCommand(id: 'table.next_cell', label: woTrMark('Next cell'), execute: host.nextCell),
        WoSimpleCommand(
            id: 'table.previous_cell', label: woTrMark('Previous cell'), execute: () => host.nextCell(back: true)),
        WoSimpleCommand(
            id: 'table.column_widths',
            use: WoCommandUse.user,
            label: woTrMark('Column width'),
            execute: host.setColumnWidths),

        // ---- Layout ----
        WoCommand<String>(
            id: 'layout.margins',
            label: woTrMark('Margins'),
            icon: 'layout.margins',
            codec: const WoStringParamCodec('name', description: 'normal, narrow, moderate, wide or custom (asks)'),
            execute: (String name) {
              if (name == 'custom') {
                host.customMargins();
                return;
              }
              final (int, int, int, int)? m = woMarginPresets[name];
              if (m == null) return;
              host.setPageSetup(WoPageSetup(marginTop: m.$1, marginBottom: m.$2, marginLeft: m.$3, marginRight: m.$4));
            }),
        WoCommand<String>(
            id: 'layout.orientation',
            label: woTrMark('Orientation'),
            icon: 'layout.orientation',
            codec: const WoStringParamCodec('name', description: 'portrait or landscape'),
            execute: (String name) {
              if (name != 'portrait' && name != 'landscape') return;
              host.setPageSetup(WoPageSetup(landscape: name == 'landscape'));
            }),
        WoCommand<String>(
            id: 'layout.size',
            label: woTrMark('Size'),
            icon: 'layout.size',
            codec: const WoStringParamCodec('name', description: 'A4, A5, A3, Letter, Legal or Executive'),
            execute: (String name) {
              final (int, int)? size = woPaperSizes[name];
              if (size == null) return;
              host.setPageSetup(WoPageSetup(pageWidth: size.$1, pageHeight: size.$2));
            }),
        WoCommand<int>(
            id: 'layout.columns',
            label: woTrMark('Columns'),
            icon: 'layout.columns',
            codec: const WoIntParamCodec('count', description: 'Number of columns'),
            execute: (int count) {
              if (count >= 1 && count <= 45) host.setColumns(count);
            },
            isEnabled: () => state.inBody),
        todoString('layout.line_numbers', woTrMark('Line numbers'), 'mode', icon: 'layout.line_numbers'),
        todoString('layout.hyphenation', woTrMark('Hyphenation'), 'mode', icon: 'layout.hyphenation'),
        // Arrange: only enabled when an object is selected (M7 and later).
        WoCommand<String>(
            id: 'layout.wrap_text',
            label: woTrMark('Wrap text'),
            icon: 'layout.wrap',
            codec: const WoStringParamCodec('mode',
                description: 'inline, square, top_bottom, behind or front: how the selected picture stands in the text'),
            execute: (String mode) {
              if (!woPictureWraps.any(((String, String) w) => w.$1 == mode)) {
                throw WoCommandException('layout.wrap_text: there is no mode "$mode"');
              }
              host.wrapPicture(mode);
            },
            isEnabled: () => host.canPlacePicture),
        WoCommand<String>(
            id: 'layout.attach_picture',
            label: woTrMark('Attach picture'),
            icon: 'layout.wrap',
            codec: const WoStringParamCodec('to',
                description: 'text (the selected picture moves with it) or page (it stays at its place on the page)'),
            execute: (String to) {
              if (to != 'text' && to != 'page') throw WoCommandException('layout.attach_picture: "to" is text or page');
              host.attachPicture(toPage: to == 'page');
            },
            isEnabled: () => host.canPlacePicture && state.pictureAttached.isNotEmpty),
        WoCommand<WoPictureTarget>(
            id: 'picture.move',
            label: woTrMark('Move picture'),
            icon: 'layout.wrap',
            codec: const WoPictureTargetCodec(),
            execute: (WoPictureTarget to) =>
                host.movePicture((to.x * 20).round(), (to.y * 20).round(), page: to.page == null ? null : to.page! - 1),
            isEnabled: () => host.canPlacePicture && state.pictureAttached.isNotEmpty),
        WoCommand<WoPictureSize>(
            id: 'picture.resize',
            label: woTrMark('Resize picture'),
            icon: 'layout.wrap',
            codec: const WoPictureSizeCodec(),
            execute: (WoPictureSize to) {
              int? twips(double? points) => points == null ? null : (points * 20).round();
              host.resizePicture(twips(to.width)!, twips(to.height)!, x: twips(to.x), y: twips(to.y));
            },
            isEnabled: () => host.canPlacePicture),
        WoCommand<WoPictureDistance>(
            id: 'picture.distance',
            label: woTrMark('Distance to text'),
            icon: 'layout.wrap',
            codec: const WoPictureDistanceCodec(),
            execute: (WoPictureDistance to) {
              int? twips(double? points) => points == null ? null : (points * 20).round();
              host.setPictureDistance(
                  left: twips(to.left), top: twips(to.top), right: twips(to.right), bottom: twips(to.bottom), side: to.side);
            },
            isEnabled: () => host.canPlacePicture && state.pictureAttached.isNotEmpty),
        WoSimpleCommand(
            id: 'layout.picture_distance',
            use: WoCommandUse.user,
            label: woTrMark('Distance to text …'),
            icon: 'layout.wrap',
            execute: host.showPictureDistance,
            isEnabled: () => host.canPlacePicture && state.pictureAttached.isNotEmpty),
        for (final (String id, String label, String all, bool forward) in <(String, String, String, bool)>[
          ('layout.bring_forward', woTrMark('Bring forward'), 'front', true),
          ('layout.send_backward', woTrMark('Send backward'), 'back', false),
        ])
          WoCommand<String>(
              id: id,
              label: label,
              icon: id,
              codec: WoStringParamCodec('to', description: 'step (past the next object) or $all (past all)'),
              execute: (String to) {
                if (to != 'step' && to != all) throw WoCommandException('$id: "to" is step or $all');
                host.orderPicture(forward: forward, all: to == all);
              },
              isEnabled: () => host.canPlacePicture && state.pictureAttached.isNotEmpty),
        WoCommand<String>(
            id: 'layout.align',
            label: woTrMark('Align'),
            icon: 'layout.align',
            codec: const WoStringParamCodec('to',
                description: 'left, center, right, top, middle or bottom: the selected picture between the margins of the page'),
            execute: (String to) {
              if (!woPictureAligns.any(((String, String) a) => a.$1 == to)) {
                throw WoCommandException('layout.align: there is no "$to"');
              }
              host.alignPicture(to);
            },
            isEnabled: () => host.canPlacePicture && state.pictureAttached.isNotEmpty),
        todo('layout.group', woTrMark('Group'), icon: 'layout.group', enabled: false),
        todoString('layout.watermark', woTrMark('Watermark'), 'kind', icon: 'layout.watermark'),
        colour('layout.page_color', woTrMark('Page colour'), 'layout.page_color', (String c) => state.pageColour = c),

        // ---- View ----
        toggle('view.navigation', woTrMark('Navigation'), () => state.navigation, (bool v) => state.navigation = v,
            icon: 'view.navigation'),
        WoCommand<int>(
            id: 'view.go_to_page',
            label: woTrMark('Go to page'),
            codec: const WoIntParamCodec('page', description: 'The number of the page, from 1'),
            execute: host.goToPage),
        WoSimpleCommand(
            id: 'view.ask_for_page',
            use: WoCommandUse.user,
            label: woTrMark('Go to page'),
            shortcut: WoShortcut('G', primary: true, alt: mac),
            execute: host.askForPage),
        WoCommand<int>(
            id: 'view.zoom',
            label: woTrMark('Zoom'),
            codec: const WoIntParamCodec('percent', description: 'Zoom in percent'),
            execute: setZoom),
        WoSimpleCommand(
            id: 'view.zoom_in',
            label: woTrMark('Zoom in'),
            icon: 'view.zoom_in',
            shortcut: const WoShortcut('Plus', primary: true),
            execute: () => setZoom(woZoomSteps.firstWhere((int z) => z > state.zoom, orElse: () => woZoomSteps.last)),
            isEnabled: () => state.zoom < woZoomSteps.last),
        WoSimpleCommand(
            id: 'view.zoom_out',
            label: woTrMark('Zoom out'),
            icon: 'view.zoom_out',
            shortcut: const WoShortcut('Minus', primary: true),
            execute: () =>
                setZoom(woZoomSteps.lastWhere((int z) => z < state.zoom, orElse: () => woZoomMin)),
            isEnabled: () => state.zoom > woZoomMin),
        fit('view.fit_page', woTrMark('Fit page'), WoZoomFit.page, 'view.fit_page'),
        fit('view.fit_width', woTrMark('Fit width'), WoZoomFit.width, 'view.fit_width'),
        WoSimpleCommand(
            id: 'view.zoom_100', label: woTrMark('Zoom 100 %'), icon: 'view.zoom_100', execute: () => setZoom(100)),
        toggle('view.multiple_pages', woTrMark('Multiple pages'), () => state.multiplePages,
            (bool v) => state.multiplePages = v,
            icon: 'view.multiple_pages'),
        WoCommand<String>(
            id: 'view.theme',
            label: woTrMark('Interface theme'),
            icon: 'view.theme',
            codec: const WoStringParamCodec('mode', description: '"light", "dark" or "system"'),
            execute: host.setTheme),
        toggle('view.dark_document', woTrMark('Dark document'), () => state.darkDocument,
            (bool v) => state.darkDocument = v,
            icon: 'view.dark_document'),
        toggle('view.formatting_marks', woTrMark('Show formatting marks'), () => state.formattingMarks,
            (bool v) => state.formattingMarks = v,
            icon: 'paragraph.formatting_marks', applyView: true, shortcut: const WoShortcut('8', primary: true, shift: true)),
        toggle('view.always_show_toolbar', woTrMark('Always show toolbar'), () => state.alwaysShowToolbar,
            (bool v) => state.alwaysShowToolbar = v,
            applyView: true),
        toggle('view.status_bar', woTrMark('Status bar'), () => state.statusBar, (bool v) => state.statusBar = v,
            applyView: true),
        toggle('view.left_panel', woTrMark('Left panel'), () => state.leftPanel, (bool v) => state.leftPanel = v),
        toggle('view.right_panel', woTrMark('Right panel'), () => state.rightPanel, (bool _) => host.toggleComments()),
        WoSimpleCommand(
            id: 'view.agent_panel',
            use: WoCommandUse.user,
            label: woTrMark('Agent chat'),
            icon: 'file.agents',
            execute: host.toggleAgentPanel,
            isChecked: () => state.agentPanel),
        toggle('view.rulers', woTrMark('Rulers'), () => state.rulers, (bool v) => state.rulers = v),
        toggle('view.margin_marks', woTrMark('Margin marks'), () => state.marginMarks,
            (bool v) => state.marginMarks = v,
            applyView: true),
      ];
}
