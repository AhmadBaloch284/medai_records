import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../config/storage_constants.dart';
import '../../models/app_user.dart';
import '../../utils/network_errors.dart';
import '../../utils/offline_cache.dart';
import '../auth_repository.dart';

/// Cloud Supabase implementation of [AuthRepository].
///
/// Passwords are managed exclusively by Supabase Auth (bcrypt on the server) —
/// this app never hashes or stores passwords itself.
class SupabaseAuthRepository implements AuthRepository {
  final sb.SupabaseClient _client;

  SupabaseAuthRepository({sb.SupabaseClient? client})
      : _client = client ?? sb.Supabase.instance.client;

  @override
  Future<AppUser?> getCurrentUser() async {
    final sessionUser = _client.auth.currentUser;
    if (sessionUser == null) return null;
    try {
      return await getUserById(sessionUser.id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AppUser> login({
    required String email,
    required String password,
    required String role,
  }) async {
    final normalized = email.trim().toLowerCase();
    try {
      final res = await _client.auth.signInWithPassword(
        email: normalized,
        password: password,
      );
      final user = res.user;
      if (user == null) {
        throw const AuthException('Wrong email or password. Please try again.');
      }
      final profile = await getUserById(user.id);
      if (profile == null) {
        await _client.auth.signOut();
        throw const AuthException(
          'Profile not found for this account. Please sign up again.',
        );
      }
      if (profile.role != role) {
        await _client.auth.signOut();
        throw AuthException(
          'This account is registered as a ${profile.role}. '
          'Please select the correct role.',
        );
      }
      return profile;
    } on AuthException {
      rethrow;
    } on sb.AuthException catch (e, st) {
      if (kDebugMode) {
        debugPrint('Supabase login AuthException: $e\n$st');
      }
      throw AuthException(
        e.message.isNotEmpty
            ? e.message
            : 'Wrong email or password. Please try again.',
      );
    } on sb.PostgrestException catch (e, st) {
      if (kDebugMode) {
        debugPrint('Supabase login PostgrestException: $e\n$st');
      }
      throw AuthException(
        kDebugMode && e.message.isNotEmpty
            ? e.message
            : friendlyErrorMessage(e),
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Supabase login error: $e\n$st');
      }
      throw AuthException(friendlyErrorMessage(e));
    }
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
    try {
      final res = await _client.auth.signUp(
        email: normalized,
        password: password,
        data: {
          'name': name.trim(),
          'role': role,
          'age': age?.toString(),
          'specialty': specialty,
        },
      );
      final user = res.user;
      if (user == null) {
        throw const AuthException('Could not create account. Please try again.');
      }
      if (res.session == null) {
        throw const AuthException(
          'Account created! Please confirm your email before logging in.',
        );
      }

      // Profile is created automatically by the DB trigger `on_auth_user_created`.
      final profile = await getUserById(user.id);
      return profile ??
          AppUser(
            id: user.id,
            name: name.trim(),
            email: normalized,
            role: role,
            age: age,
            specialty: specialty,
          );
    } on AuthException {
      rethrow;
    } on sb.AuthException catch (e, st) {
      if (kDebugMode) {
        debugPrint('Supabase signUp AuthException: $e\n$st');
      }
      throw AuthException(
        e.message.isNotEmpty
            ? e.message
            : 'Could not create account. Please try again.',
      );
    } on sb.PostgrestException catch (e, st) {
      if (kDebugMode) {
        debugPrint('Supabase signUp PostgrestException: $e\n$st');
      }
      throw AuthException(
        kDebugMode && e.message.isNotEmpty
            ? e.message
            : friendlyErrorMessage(e),
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Supabase signUp error: $e\n$st');
      }
      throw AuthException(friendlyErrorMessage(e));
    }
  }

  @override
  Future<AppUser?> getUserById(String id) async {
    final row = await _client
        .from('profiles')
        .select('id, name, email, role, age, specialty')
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    return AppUser.fromMap(row);
  }

  @override
  Future<void> updateProfile({
    required String id,
    required String name,
    int? age,
    String? specialty,
  }) async {
    final updates = <String, Object?>{'name': name.trim()};
    if (age != null) updates['age'] = age;
    if (specialty != null) updates['specialty'] = specialty;
    await _client.from('profiles').update(updates).eq('id', id);
  }

  @override
  Future<bool> changePassword({
    required String id,
    required String currentPassword,
    required String newPassword,
  }) async {
    final email = _client.auth.currentUser?.email;
    if (email == null) return false;
    try {
      // Re-authenticate to verify the current password before updating.
      await _client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
      await _client.auth.updateUser(
        sb.UserAttributes(password: newPassword),
      );
      return true;
    } on sb.AuthException {
      return false;
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim().toLowerCase());
    } on sb.AuthException catch (e) {
      throw AuthException(e.message);
    } catch (e) {
      throw AuthException(friendlyErrorMessage(e));
    }
  }

  @override
  Future<void> deleteAccount() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;

    // 1. Delete all PDF files owned by this user from private Storage bucket.
    try {
      final bucket = _client.storage.from(kReportsBucket);
      final files = await bucket.list(path: uid);
      if (files.isNotEmpty) {
        final paths = files.map((f) => '$uid/${f.name}').toList();
        await bucket.remove(paths);
      }
    } catch (_) {
      // Continue with account deletion even if folder is empty.
    }

    // 2. Delete auth.users row via RPC (cascades to profiles, reports,
    //    readings, access_tokens, and token_attempts).
    await _client.rpc('delete_my_account');

    // 3. Clear local session, encrypted cached PDFs, and encryption key.
    await OfflineCache.clearAll(deleteEncryptionKey: true);
    try {
      await _client.auth.signOut();
    } catch (_) {}
  }

  @override
  Future<void> logout() async {
    await OfflineCache.clearAll();
    await _client.auth.signOut();
  }
}
