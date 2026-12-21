// Keyboard shortcuts of commands.

part of '../wo_core.dart';

/// A keyboard shortcut, independent of the platform and of wxDart.
///
/// [primary] is the Command key on macOS and the Ctrl key elsewhere, so that
/// one definition serves all platforms. The app converts key events into a
/// [WoShortcut] and asks [WoCommandRegistry.findByShortcut].
///
/// ```dart
/// const WoShortcut bold = WoShortcut('B', primary: true);
/// bold.label(mac: false);   // 'Ctrl+B'
/// bold.label(mac: true);    // '⌘B'
/// ```
class WoShortcut {
  /// Creates a shortcut for [key] with the given modifiers.
  ///
  /// [key] is an upper case letter or digit, or one of the names in
  /// [namedKeys].
  const WoShortcut(this.key, {this.primary = false, this.shift = false, this.alt = false});

  /// Names of the keys that are not letters or digits.
  static const List<String> namedKeys = <String>[
    'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10', 'F11', 'F12',
    'Enter', 'Tab', 'Space', 'Backspace', 'Delete', 'Insert', 'Escape',
    'Home', 'End', 'PageUp', 'PageDown', 'Left', 'Right', 'Up', 'Down',
    'Plus', 'Minus', 'Comma', 'Period',
  ];

  /// The key, see [namedKeys].
  final String key;

  /// The Command key on macOS, the Ctrl key elsewhere.
  final bool primary;

  /// The Shift key.
  final bool shift;

  /// The Alt key (Option on macOS).
  final bool alt;

  /// Whether [key] is a valid key name.
  bool get isValid => RegExp(r'^[A-Z0-9]$').hasMatch(key) || namedKeys.contains(key);

  /// The text shown in menus and tooltips, e.g. "Ctrl+Shift+N" or "⇧⌘N".
  String label({required bool mac}) {
    if (mac) {
      return '${alt ? '⌥' : ''}${shift ? '⇧' : ''}${primary ? '⌘' : ''}$key';
    }
    final List<String> parts = <String>[
      if (primary) 'Ctrl',
      if (alt) 'Alt',
      if (shift) 'Shift',
      key,
    ];
    return parts.join('+');
  }

  @override
  bool operator ==(Object other) =>
      other is WoShortcut &&
      other.key == key &&
      other.primary == primary &&
      other.shift == shift &&
      other.alt == alt;

  @override
  int get hashCode => Object.hash(key, primary, shift, alt);

  @override
  String toString() => label(mac: false);
}
