import '../../database/db_helper.dart';
import '../../models/app_user.dart';
import '../../utils/password_hasher.dart';
import '../auth_repository.dart';

/// Local SQLite implementation of [AuthRepository].
class SqliteAuthRepository implements AuthRepository {
  final DbHelper _db;
  AppUser? _current;

  SqliteAuthRepository({DbHelper? db}) : _db = db ?? DbHelper.instance;

  @override
  Future<AppUser?> getCurrentUser() async => _current;

  @override
  Future<AppUser> login({
    required String email,
    required String password,
    required String role,
  }) async {
    final normalized = email.trim().toLowerCase();
    final saved = await _db.getUserByEmail(normalized);
    final storedHash = saved?['password'] as String?;
    if (saved == null ||
        storedHash == null ||
        !await verifyPassword(password, storedHash)) {
      throw const AuthException('Wrong email or password. Please try again.');
    }
    if (saved['role'] != role) {
      throw AuthException(
        'This account is registered as a ${saved['role']}. '
        'Please select the correct role.',
      );
    }
    _current = AppUser.fromMap(saved);
    return _current!;
  }

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required String role,
    int? age,
    String? specialty,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (await _db.getUserByEmail(normalized) != null) {
      throw const AuthException(
        'This email is already registered. Please log in.',
      );
    }
    final id = await _db.insertUser(
      name: name,
      email: normalized,
      password: password,
      role: role,
      age: age,
      specialty: specialty,
    );
    _current = AppUser(
      id: id.toString(),
      name: name.trim(),
      email: normalized,
      role: role,
      age: age,
      specialty: specialty,
    );
    return _current!;
  }

  @override
  Future<AppUser?> getUserById(String id) async {
    final parsed = int.tryParse(id);
    if (parsed == null) return null;
    final row = await _db.getUserById(parsed);
    return row == null ? null : AppUser.fromMap(row);
  }

  @override
  Future<void> updateProfile({
    required String id,
    required String name,
    int? age,
    String? specialty,
  }) {
    return _db.updateProfile(
      id: int.parse(id),
      name: name,
      age: age,
      specialty: specialty,
    );
  }

  @override
  Future<bool> changePassword({
    required String id,
    required String currentPassword,
    required String newPassword,
  }) {
    return _db.changePassword(
      id: int.parse(id),
      current: currentPassword,
      newPassword: newPassword,
    );
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    // Local SQLite has no email server.
  }

  @override
  Future<void> deleteAccount() async {
    _current = null;
  }

  @override
  Future<void> logout() async {
    _current = null;
  }
}
