import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

void main() {
  test('valid paragraph ids', () {
    expect(woIsValidParaId('0A1B2C3D'), isTrue);
    expect(woIsValidParaId('7FFFFFFF'), isTrue);
  });

  test('invalid paragraph ids', () {
    expect(woIsValidParaId('80000000'), isFalse);
    expect(woIsValidParaId('0a1b2c3d'), isFalse);
    expect(woIsValidParaId('123'), isFalse);
    expect(woIsValidParaId('0A1B2C3DE'), isFalse);
  });
}
