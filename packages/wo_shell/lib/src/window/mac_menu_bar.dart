// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The menu bar of macOS in wxDart Native.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'app_kinds.dart';
import 'start_frame.dart';
import 'welcome_panel.dart';

/// Gives [frame] the menu bar that a program has on macOS, in wxDart Native;
/// does nothing elsewhere. Call it in the constructor of every frame, before
/// the frame binds its own char hook.
///
/// Without it the menu bar is that of the Flutter runner (`MainMenu.xib`).
/// macOS offers a key with Command to the menu bar before the window, and
/// the runner's Edit menu has Cmd+C, Cmd+X, Cmd+V and Cmd+A: wxWidgets accepts
/// them, finds no menu bar of its own and drops them, so the window never got
/// these keys. The items of this Edit menu execute the commands `edit.copy`
/// and so on of [commands].
///
/// While a native text field has the focus, macOS itself sends Cut, Copy,
/// Paste and Select all there. It needs the menu for that, also in a window without
/// [commands].
///
/// ```dart
/// woSetMacMenuBar(this, commands);
/// ```
void woSetMacMenuBar(WxFrame frame, [WoCommandRegistry? commands]) {
  if (!wxUsesNative() || !wxIsMac()) return;

  // Not while a dialog is in front: the menu bar stays, and its items would
  // change the document behind the dialog.
  bool isActive = false;
  frame.bindActivateEvent((WxActivateEvent event) {
    event.skip();
    isActive = event.getActive();
  });

  final WxMenu edit = WxMenu();
  void add(int id, String label, String command, {String key = ''}) {
    edit.appendItem(id, key.isEmpty ? label : '$label\t$key');
    frame.bindMenuEvent((_) {
      if (isActive && commands?.find(command) != null) commands!.executeById(command);
    }, id);
    frame.bindUpdateUIEvent(
        (WxUpdateUIEvent event) => event.enable(isActive && (commands?.find(command)?.isEnabled ?? false)), id);
  }

  // Undo and Redo without their keys: unlike the others, wxWidgets does not
  // send them to a text field with the focus. There the runner undoes
  // (macos/Runner/MainFlutterWindow.swift), elsewhere the char hook of the frame.
  add(wxID_UNDO, woTr('Undo'), 'edit.undo');
  add(wxID_REDO, woTr('Redo'), 'edit.redo');
  edit.appendSeparator();
  // (Ctrl is the Command key here)
  add(wxID_CUT, woTr('Cut'), 'edit.cut', key: 'Ctrl+X');
  add(wxID_COPY, woTr('Copy'), 'edit.copy', key: 'Ctrl+C');
  add(wxID_PASTE, woTr('Paste'), 'edit.paste', key: 'Ctrl+V');
  add(wxID_SELECTALL, woTr('Select all'), 'edit.select_all', key: 'Ctrl+A');

  frame.bindCharHookEvent((WxKeyEvent event) {
    if (!_onRedoKey(event, commands)) event.skip();
  });
  // Quit in the menu of the application: wxWidgets would leave its main loop
  // at once, without a question about unsaved changes.
  frame.bindMenuEvent((_) => Timer.run(_quit), wxID_EXIT);

  // wxWidgets shows this item in the menu of the application, above Quit
  edit.appendItem(wxID_ABOUT, woTr('About WxOffice'));
  frame.bindMenuEvent((_) => woShowAbout(frame), wxID_ABOUT);

  frame.setMenuBar(WxMenuBar()..append(edit, woTr('Edit')));
}

// Shift+Cmd+Z, the second key for Redo that is usual on macOS.
bool _onRedoKey(WxKeyEvent event, WoCommandRegistry? commands) {
  if (event.getKeyCode() != 0x5A || !event.cmdDown() || !event.shiftDown() || event.altDown()) return false;
  final Object? target = event.getEventObject();
  if (target is WxTextCtrl || target is WxComboBox || commands?.find('edit.redo') == null) return false;
  commands!.executeById('edit.redo');
  return true;
}

// The document windows close, those with changes ask; the application ends
// with the last of them (see woDocumentWindowClosed).
void _quit() {
  if (woHasDocumentWindows) {
    woQuitPending = true;
    woCloseDocumentWindows();
  } else {
    WxStartFrame.closeStart();
  }
}
