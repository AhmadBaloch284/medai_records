import '../models/app_user.dart';

/// User-friendly error thrown by [AuthRepository] operations.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Contract for authentication and user profile operations.
abstract class AuthRepository {
  /// Returns the currently logged-in user (restored from session), or `null`.
  Future<AppUser?> getCurrentUser();

  Future<AppUser> login({
    required String email,
    required String password,
    required String role,
  });

  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required String role,
    int? age,
    String? specialty,
  });

  Future<AppUser?> getUserById(String id);

  Future<void> updateProfile({
    required String id,
    required String name,
    int? age,
    String? specialty,
  });

  /// Returns `false` if [currentPassword] is incorrect.
  Future<bool> changePassword({
    required String id,
    required String currentPassword,
    required String newPassword,
  });

  Future<void> sendPasswordReset(String email);

  /// Permanently deletes the current user's account and all cloud data.
  Future<void> deleteAccount();

  Future<void> logout();
}
