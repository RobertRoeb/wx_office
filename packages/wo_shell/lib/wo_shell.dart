// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

/// The user interface shared by the apps of wx_office, written with wxDart.
///
/// An app describes its ribbon as data and lets [WxMainRibbon] build it;
/// commands come from a `WoCommandRegistry` of `wo_core`.
///
/// ```dart
/// final WxMainRibbon ribbon = WxMainRibbon(frame, registry, tabs,
///     onError: (String message) => wxMessageBox(message), onClicked: (String id) {});
/// final WxBitmapBundle icon = wxArtBitmap('edit.copy', wxSmallIconSize);
/// ```
///
/// | Part | Contents |
/// | --- | --- |
/// | ribbon | [WoRibbonTab] and the other parts of a ribbon as data, [WxMainRibbon] |
/// | icons | [wxArtBitmap]: the SVG icons of `art/` (`icons.g.dart`, made by `tool/gen_icons.dart`) |
/// | windows | [WoWindowModel] (one or several document windows), [WoAppKind], [WxStartFrame], [WxWelcomePanel], [WxSettingsPage], [woSetMacMenuBar] |
/// | images in documents | [woEditImage], [woEditDrawing]: a [WoEmbeddedImage] is edited in the paint or drawing program ([WoImageEditor]) |
/// | files for programs | [woFileAt], [woIsAllowed], [woFileToWrite], [woReadFileFor]: files by their path, in the folders the user allows |
/// | recovery | [WoBackup] of documents with unsaved changes, [woOfferRecovered] after a crash |
/// | recent | [woRecentFiles]: the documents opened last, [WxRecentList] shows them |
/// | settings | [WoSettings], [woReadSetting], [woWriteSetting]: kept between two runs; [woUserName] for comments, [woNoticeBrowserStorage] once in Safari |
/// | resources | [WxBundledResources]: fonts and hyphenation patterns loaded on demand |
library;

export 'src/art/art.dart';
export 'src/colour/colour_dialog.dart';
export 'src/ribbon/main_ribbon.dart';
export 'src/ribbon/ribbon_spec.dart';
export 'src/view/path_painter.dart';
export 'src/view/resources.dart';
export 'src/view/text_ascent.dart';
export 'src/window/app_kinds.dart';
export 'src/window/embedded_image.dart';
export 'src/window/image_formats.dart';
export 'src/window/mac_menu_bar.dart';
export 'src/window/new_tab.dart';
export 'src/window/program_files.dart';
export 'src/window/recent_files.dart';
export 'src/window/recovery.dart';
export 'src/window/recovery_place.dart' show woDataFolder, woTabCameBack;
export 'src/window/settings.dart';
export 'src/window/settings_page.dart';
export 'src/window/start_frame.dart';
export 'src/window/storage_notice.dart';
export 'src/window/user_name.dart';
export 'src/window/welcome_panel.dart';
export 'src/window/window_gone.dart';
export 'src/window/window_model.dart';
export 'src/window/window_title.dart';
