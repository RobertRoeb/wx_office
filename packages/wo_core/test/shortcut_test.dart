import 'package:test/test.dart';
import 'package:wo_core/wo_core.dart';

void main() {
  test('labels', () {
    const WoShortcut bold = WoShortcut('B', primary: true);
    expect(bold.label(mac: false), 'Ctrl+B');
    expect(bold.label(mac: true), '⌘B');
    const WoShortcut redo = WoShortcut('Z', primary: true, shift: true);
    expect(redo.label(mac: false), 'Ctrl+Shift+Z');
    expect(redo.label(mac: true), '⇧⌘Z');
    expect(const WoShortcut('F7', alt: true).label(mac: false), 'Alt+F7');
  });

  test('equality and validity', () {
    expect(const WoShortcut('B', primary: true), const WoShortcut('B', primary: true));
    expect(const WoShortcut('B', primary: true) == const WoShortcut('B'), isFalse);
    expect(const WoShortcut('PageDown').isValid, isTrue);
    expect(const WoShortcut('b').isValid, isFalse);
    expect(const WoShortcut('Ctrl').isValid, isFalse);
  });
}
