// The kinds of document that New offers besides the one of the window.

import 'package:wx_dart/wx_dart.dart';

/// A further kind of document on the New page of the backstage, e.g. an
/// image in the word processor. The app registers them in
/// [woNewDocumentKinds], so that the programs need not know each other.
///
/// ```dart
/// woNewDocumentKinds.add(WoNewDocumentKind(
///     title: woTrMark('Blank image'),
///     subtitle: woTrMark('A picture of 1024 × 768 pixels'),
///     icon: 'paint.image',
///     create: (WxWindow parent) => WxPaintFrame().show()));
/// ```
class WoNewDocumentKind {
  /// Creates the entry; [title] and [subtitle] are English, marked with
  /// `woTrMark`.
  const WoNewDocumentKind({required this.title, required this.subtitle, required this.icon, required this.create});

  /// The text of the entry and the line below it.
  final String title;
  final String subtitle;

  /// The name of the icon in `art/` (32 × 32).
  final String icon;

  /// Shows a new document of this kind; [parent] is the window of New.
  final void Function(WxWindow parent) create;
}

/// The further kinds of document, in the order they are offered.
final List<WoNewDocumentKind> woNewDocumentKinds = <WoNewDocumentKind>[];
