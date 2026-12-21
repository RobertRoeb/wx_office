import 'package:test/test.dart';
import 'package:wo_fonts/wo_fonts.dart';

void main() {
  test('substitutes of Microsoft fonts', () {
    expect(woMetricCompatibleFont('Calibri'), 'Carlito');
    expect(woMetricCompatibleFont('TIMES NEW ROMAN'), 'Liberation Serif');
    expect(woMetricCompatibleFont('Comic Sans MS'), isNull);
  });
}
