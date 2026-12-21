import 'package:test/test.dart';
import 'package:wo_core/wo_core.dart';

void main() {
  test('woTr returns the text unchanged', () {
    expect(woTr('Bold'), 'Bold');
    expect(woTr('Open', context: 'File menu'), 'Open');
    expect(woTrMark('Italic'), 'Italic');
  });

  test('woTr fills in placeholders', () {
    expect(woTr('Page {page} of {pages}', args: <String, String>{'page': '2', 'pages': '7'}), 'Page 2 of 7');
    expect(woTr('{a}{a}', args: <String, String>{'a': 'x'}), 'xx');
    expect(woTr('No {placeholder}'), 'No {placeholder}');
  });
}
