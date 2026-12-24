// What a program may do.

part of '../wo_core.dart';

/// The level of access of a program, each with all of the one before. The user
/// chooses it in wxoffice, never the program.
enum WoAccess {
  /// Level 0: reads the open document.
  read,

  /// Level 1: changes the open document, too. The user sees the changes, can
  /// undo them, and decides whether they are saved.
  edit,

  /// Level 2: opens, saves and exports files, too, in the folders of the
  /// [WoGrant].
  files;

  /// Whether this level has what [needed] has.
  bool includes(WoAccess needed) => index >= needed.index;
}

/// A folder with all that is in it: [path] in the file store [place]
/// (`computer`, `browser` or the name of a file service).
typedef WoFolder = ({String place, String path});

/// What the user allows a program to do, given with every
/// [WoCommandRegistry.call].
///
/// ```dart
/// const WoGrant grant =
///     WoGrant(WoAccess.files, folders: <WoFolder>[(place: 'computer', path: '/Users/ada/Reports')]);
/// ```
class WoGrant {
  /// Allows [access], files only in [folders].
  const WoGrant(this.access, {this.folders = const <WoFolder>[]});

  /// Level 0, see [WoAccess.read].
  static const WoGrant read = WoGrant(WoAccess.read);

  /// Level 1, see [WoAccess.edit]: what a program gets if the user chooses
  /// nothing else.
  static const WoGrant edit = WoGrant(WoAccess.edit);

  /// The level.
  final WoAccess access;

  /// Where files may be read and written; none if empty. The document of the
  /// window can be saved into its own file wherever that is.
  final List<WoFolder> folders;
}
