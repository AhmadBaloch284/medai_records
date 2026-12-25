import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

/// Salted PBKDF2-HMAC-SHA256 password hashing for the legacy local SQLite
/// fallback ONLY.
///
/// NOTE: When using Supabase (the active backend in `main.dart`), this helper
/// is NOT called at all — Supabase Auth hashes passwords with bcrypt on the
/// server.
///
/// Stored format: `pbkdf2$<iterations>$<saltHex>$<hashHex>`
const int kDefaultPbkdf2Iterations = 100000;
const int kSaltBytes = 16;
const int kDerivedKeyBits = 256;

String _toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _fromHex(String hex) => [
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ];

/// Constant-time comparison to avoid leaking timing hints.
bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Generates a random salt and derives a salted PBKDF2-HMAC-SHA256 hash.
Future<String> hashPassword(
  String password, {
  int iterations = kDefaultPbkdf2Iterations,
  List<int>? saltOverride,
}) async {
  final rnd = Random.secure();
  final salt = saltOverride ?? List<int>.generate(kSaltBytes, (_) => rnd.nextInt(256));

  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: kDerivedKeyBits,
  );
  final key = await pbkdf2.deriveKey(
    secretKey: SecretKey(utf8.encode(password)),
    nonce: salt,
  );
  final derivedBytes = await key.extractBytes();
  return 'pbkdf2\$$iterations\$${_toHex(salt)}\$${_toHex(derivedBytes)}';
}

/// Verifies [password] against a stored `pbkdf2$<iter>$<saltHex>$<hashHex>` value.
Future<bool> verifyPassword(String password, String storedHash) async {
  final parts = storedHash.split('\$');
  if (parts.length != 4 || parts[0] != 'pbkdf2') return false;

  final iterations = int.tryParse(parts[1]);
  if (iterations == null || iterations < 1000) return false;

  try {
    final salt = _fromHex(parts[2]);
    final expected = _fromHex(parts[3]);
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: expected.length * 8,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final actual = await key.extractBytes();
    return _constantTimeEquals(actual, expected);
  } catch (_) {
    return false;
  }
}
