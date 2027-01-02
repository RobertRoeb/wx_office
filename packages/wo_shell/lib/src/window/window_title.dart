// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The title of a window with a document.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// Shows the [name] of its document in the title of [frame], and whether it
/// has changes that are not saved: with an asterisk before the name, as in
/// "*Report.docx – WxOffice", so that it is seen in the task bar and in a
/// narrow browser tab, too. In wxDart Native on macOS the close button has a dot
/// instead, as is usual there.
///
/// ```dart
/// woShowDocumentTitle(this, _session.name, isModified: _session.isModified);
/// ```
void woShowDocumentTitle(WxFrame frame, String name, {required bool isModified}) {
  final bool asterisk = isModified && !(wxUsesNative() && wxIsMac());
  final String title =
      woTr('{document} – WxOffice', args: <String, String>{'document': asterisk ? '*$name' : name});
  // (called after every change of the document)
  if (frame.getTitle() != title) frame.setTitle(title);
  frame.indicateModified(isModified);
}
