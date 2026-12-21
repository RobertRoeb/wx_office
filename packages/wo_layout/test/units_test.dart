import 'package:test/test.dart';
import 'package:wo_layout/wo_layout.dart';

void main() {
  test('A4 in twips matches Word', () {
    expect(woCmToTwips(21.0), 11906);
    expect(woCmToTwips(29.7), 16838);
  });

  test('points and pixels', () {
    expect(woPointsToTwips(12.0), 240);
    expect(woTwipsToPixels(1440, 96.0), 96.0);
    expect(woTwipsToCm(1440), closeTo(2.54, 1e-9));
  });
}
