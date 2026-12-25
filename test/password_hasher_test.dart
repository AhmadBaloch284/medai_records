import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/password_hasher.dart';

void main() {
  group('hashPassword & verifyPassword (PBKDF2-HMAC-SHA256)', () {
    test('produces salted pbkdf2 format with unique salts per call', () async {
      final h1 = await hashPassword('doctor123', iterations: 2000);
      final h2 = await hashPassword('doctor123', iterations: 2000);

      expect(h1, startsWith('pbkdf2\$2000\$'));
      expect(h1.split('\$').length, 4);
      expect(h1, isNot(h2)); // random salt guarantees unique outputs
    });

    test('verifies matching password and rejects wrong password', () async {
      final stored = await hashPassword('MyStr0ng!Pass', iterations: 2000);

      expect(await verifyPassword('MyStr0ng!Pass', stored), isTrue);
      expect(await verifyPassword('wrong-password', stored), isFalse);
      expect(await verifyPassword('MyStr0ng!Pass', 'not-a-valid-hash'), isFalse);
    });
  });
}
