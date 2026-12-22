// The start page: the welcome text and the programs of wxoffice.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/art.dart';
import 'app_kinds.dart';
import 'welcome_panel.dart';

/// The start page of wxoffice: the welcome text, and a button for every
/// program of [woAppKinds] and one to open a file of any of them.
///
/// On the desktop the welcome text is on the left and the buttons on the
/// right; in touch mode (a phone, a tablet, a window narrower than 700
/// pixels) the buttons are on top. When a program has shown its window,
/// the start page is hidden; it is shown again with [showStart] when the
/// last document window has been closed (see `woDocumentWindowClosed`).
///
/// ```dart
/// WxStartFrame.showStart();
/// ```
class WxStartFrame extends WxFrame {
  WxStartFrame._() : super(null, -1, 'WxOffice', size: const WxSize(980, 660)) {
    bindSysColourChangedEvent(_onSysColourChanged);
    bindCloseWindowEvent(_onClose);
    _build();
    centre();
  }

  static WxStartFrame? _instance;

  /// Shows the start page; makes it the first time.
  static void showStart() {
    final WxStartFrame frame = _instance ??= WxStartFrame._();
    frame._busy = false;
    frame.show();
    frame.raise();
  }

  bool _touch = false;
  WxWindow? _actions;
  WxWindow? _welcome;
  WxWindow? _line;

  // a program is starting: further clicks wait for it
  bool _busy = false;

  // ---- Layout ----

  void _build() {
    _actions?.destroy();
    _welcome?.destroy();
    _line?.destroy();
    final bool touch = _touch = wxTheApp.isTouch();
    final WxPanel actions = _buildActions(touch);
    final int clientWidth = getClientSize().x;
    final int width = touch ? ((clientWidth > 0 ? clientWidth : 360) - 40).clamp(260, 640) : 440;
    final WxWelcomePanel welcome = WxWelcomePanel(this, width: width);
    _actions = actions;
    _welcome = welcome;
    final WxStaticLine line = _line = WxStaticLine(this, -1, style: touch ? wxLI_HORIZONTAL : wxLI_VERTICAL);
    final WxBoxSizer sizer = WxBoxSizer(touch ? wxVERTICAL : wxHORIZONTAL);
    if (touch) {
      sizer.add(actions, flag: wxEXPAND);
      sizer.add(line, flag: wxEXPAND);
      sizer.add(welcome, proportion: 1, flag: wxEXPAND);
    } else {
      sizer.add(welcome, proportion: 3, flag: wxEXPAND);
      sizer.add(line, flag: wxEXPAND);
      sizer.add(actions, proportion: 2, flag: wxEXPAND);
    }
    setSizer(sizer);
    layout();
  }

  // The buttons: one per program and Open. On the desktop in a column, each
  // with the line below it; in touch mode in a row.
  WxPanel _buildActions(bool touch) {
    final WxPanel panel = WxPanel(this, -1);
    final WxBoxSizer sizer = WxBoxSizer(touch ? wxHORIZONTAL : wxVERTICAL);
    int id = 5940;
    void addButton(String label, String subtitle, String icon, void Function() onClick) {
      final int buttonId = id++;
      final WxButton button = WxButton(panel, buttonId, label);
      button.setBitmap(wxArtBitmap(icon, touch ? 24 : 32), direction: touch ? wxTOP : wxLEFT);
      panel.bindButtonEvent((_) => onClick(), buttonId);
      if (touch) {
        sizer.add(button, proportion: 1, flag: wxALL, border: 6);
        return;
      }
      sizer.add(button, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 16);
      final WxStaticText text = WxStaticText(panel, -1, subtitle);
      sizer.add(text, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    }

    if (!touch) {
      final WxStaticText heading = WxStaticText(panel, -1, woTr('Start'));
      heading.setFont(WxFont(16, weight: wxFONTWEIGHT_BOLD));
      sizer.add(heading, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    }
    for (final WoAppKind kind in woAppKinds) {
      addButton(woTr(kind.title), woTr(kind.subtitle), kind.icon, () => _start(kind.newDocument));
    }
    addButton(woTr('Open'), _openSubtitle(), 'file.open', _open);
    panel.setSizer(sizer);
    return panel;
  }

  String _openSubtitle() => woTr('A file: {types}', args: <String, String>{
        'types': <String>[for (final WoAppKind kind in woAppKinds) woTr(kind.fileTypes)].join(', '),
      });

  void _onSysColourChanged(WxSysColourChangedEvent event) {
    event.skip();
    if (wxTheApp.isTouch() != _touch) {
      // not while the event goes to the windows that are replaced
      Timer(Duration.zero, _build);
    }
  }

  // ---- Starting a program ----

  Future<void> _start(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    _busy = true;
    try {
      await action();
    } on Object catch (e) {
      _busy = false;
      final WxMessageDialog dialog =
          WxMessageDialog(this, woTr('The file could not be opened.'), caption: 'WxOffice', style: wxOK | wxICON_ERROR);
      dialog.setExtendedMessage('$e');
      dialog.showModal((int ret, Object? _) {});
      return;
    }
    // the program has shown its window
    hide();
  }

  void _open() {
    if (_busy) {
      return;
    }
    final List<String> patterns = <String>[
      for (final WoAppKind kind in woAppKinds)
        for (final String extension in kind.extensions) '*.$extension',
    ];
    final String all = patterns.join(';');
    final StringBuffer wildcard = StringBuffer('${woTr('All documents')} ($all)|$all');
    for (final WoAppKind kind in woAppKinds) {
      final String own = <String>[for (final String extension in kind.extensions) '*.$extension'].join(';');
      wildcard.write('|${woTr(kind.fileTypes)} ($own)|$own');
    }
    final WxFileDialog dialog = WxFileDialog(this, woTr('Open'),
        defaultWildCard: wildcard.toString(), style: wxFD_OPEN | wxFD_FILE_MUST_EXIST);
    dialog.showModal((int ret, Object? _) {
      // taken in the callback: wxDart Native destroys the dialog after it
      final WxFileStoreFile? file = ret == wxID_OK ? dialog.getStoreFile() : null;
      if (file == null) {
        return;
      }
      for (final WoAppKind kind in woAppKinds) {
        if (kind.opens(file.name)) {
          _start(() => kind.openFile(file));
          return;
        }
      }
      final WxMessageDialog error = WxMessageDialog(
          this, woTr('{name} is not a file of WxOffice.', args: <String, String>{'name': file.name}),
          caption: 'WxOffice', style: wxOK | wxICON_ERROR);
      error.showModal((int ret, Object? _) {});
    });
  }

  // Closing the start page ends the application when no document is open;
  // otherwise it is only hidden.
  void _onClose(WxCloseEvent event) {
    if (event.canVeto() && woHasDocumentWindows) {
      event.veto(true);
      hide();
      return;
    }
    _instance = null;
    destroy();
  }
}
