// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The notice that Safari deletes files kept in the browser.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'recovery_place.dart';
import 'settings.dart';

const String _setting = 'browserStorageNoticeShown';
bool _shown = false;

/// To be called after a file was written to [store]: tells the user once
/// that the browser may delete it, if [store] is the storage of a browser that
/// does so after a while without a visit (Safari, see [woBrowserForgets]).
///
/// Completes when the user has closed the notice, at once if there is none.
/// That it was shown is kept in the same storage: when Safari has deleted
/// the files, the notice comes again.
Future<void> woNoticeBrowserStorage(WxWindow parent, WxFileStore store) async {
  if (_shown || store is! WxBrowserFileStore || !woBrowserForgets) return;
  _shown = true;
  if (await woReadSetting(_setting) == true) return;
  final Completer<void> closed = Completer<void>();
  final WxMessageDialog dialog = WxMessageDialog(
      parent, woTr('This browser may delete files that are saved in it.'),
      caption: 'WxOffice', style: wxOK | wxICON_INFORMATION);
  dialog.setExtendedMessage(woTr('Safari does so when WxOffice has not been used for about a week. '
      'Keep a copy of important documents on this device: File, Save as, Browse.'));
  dialog.showModal((int ret, Object? _) => closed.complete());
  await closed.future;
  await woWriteSetting(_setting, true);
}
