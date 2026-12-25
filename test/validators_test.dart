import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/validators.dart';

void main() {
  group('Validators', () {
    test('validates names', () {
      expect(Validators.name(''), isNotNull);
      expect(Validators.name('Al'), isNotNull);
      expect(Validators.name('Ali'), isNull);
    });

    test('validates emails', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('not-an-email'), isNotNull);
      expect(Validators.email('patient@medicare.com'), isNull);
    });

    test('validates age range 1-120', () {
      expect(Validators.age(''), isNotNull);
      expect(Validators.age('0'), isNotNull);
      expect(Validators.age('121'), isNotNull);
      expect(Validators.age('abc'), isNotNull);
      expect(Validators.age('25'), isNull);
    });

    test('validates passwords and confirmation', () {
      expect(Validators.password(''), isNotNull);
      expect(Validators.password('12345'), isNotNull);
      expect(Validators.password('123456'), isNull);
      expect(Validators.confirmPassword('123456', '654321'), isNotNull);
      expect(Validators.confirmPassword('123456', '123456'), isNull);
    });

    test('validates specialty and 6-char token', () {
      expect(Validators.specialty(null), isNotNull);
      expect(Validators.specialty('Cardiologist'), isNull);
      expect(Validators.token('12345'), isNotNull);
      expect(Validators.token('ABC123'), isNull);
    });
  });
}
