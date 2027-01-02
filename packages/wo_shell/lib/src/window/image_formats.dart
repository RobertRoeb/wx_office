// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Images on the clipboard as files.

import 'package:wx_dart/wx_dart.dart';

/// PNG files on the clipboard of the system, null where wxDart has no such
/// format or does not need it. In wxWidgets for Windows it is a format of its
/// own: one made from the name "PNG" is not recognised when it is received.
final WxDataFormat? woPngFormat = !wxUsesNative()
    ? null
    : wxIsMac()
        ? WxDataFormat.fromId('public.png')
        : wxIsMSW()
            ? WxDataFormat(wxDF_PNG)
            : null;

/// The formats of image files on the clipboard, the best one first: their
/// data is taken as it is (wxWidgets gives bitmaps only as pixels). In
/// browsers, images are always PNG files.
final List<WxDataFormat> woImageFormats = <WxDataFormat>[
  if (wxUsesNative())
    WxDataFormat.fromId(wxIsMac()
        ? 'public.jpeg'
        : wxIsMSW()
            ? 'JFIF'
            : 'image/jpeg'),
  ?woPngFormat,
];

/// Whether the clipboard may have a picture. Always true in a browser, which does not tell before it is
/// read; in wxDart Flutter only pictures of this program count, others it cannot read.
bool woClipboardMayHavePicture() {
  if (wxIsWeb()) return true;
  final WxClipboard clipboard = wxGetClipboard();
  return <WxDataFormat>[WxDataFormat(wxDF_BITMAP), ...woImageFormats].any(clipboard.isSupported);
}

/// Whether [a] and [b] are the same format. Their names are compared only
/// where the types do not tell: wxWidgets shows an error message for the name
/// of a standard format.
bool woIsSameFormat(WxDataFormat a, WxDataFormat b) {
  if (a.getType() != b.getType()) return false;
  return a.getType() != wxDF_PRIVATE || a.getId() == b.getId();
}
