import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../models/access_token.dart';
import '../../utils/network_errors.dart';
import '../token_repository.dart';

/// Cloud Supabase implementation of [TokenRepository].
///
/// All token generation, hashing, expiry checks, and brute-force locking run
/// on the Postgres server using server time (`now()`).
class SupabaseTokenRepository implements TokenRepository {
  final sb.SupabaseClient _client;

  SupabaseTokenRepository({sb.SupabaseClient? client})
      : _client = client ?? sb.Supabase.instance.client;

  @override
  Future<AccessToken> createToken({
    required String patientId,
    required String doctorId,
    required int hours,
  }) async {
    final res = await _client.rpc(
      'create_access_token',
      params: {'p_doctor_id': doctorId, 'p_hours': hours},
    );
    return AccessToken.fromMap(Map<String, Object?>.from(res as Map));
  }

  @override
  Future<AccessToken?> getActiveToken(String patientId, String doctorId) async {
    final res = await _client.rpc(
      'get_active_token_info',
      params: {'p_doctor_id': doctorId},
    );
    if (res == null) return null;
    return AccessToken.fromMap(Map<String, Object?>.from(res as Map));
  }

  @override
  Future<void> revokeToken(String id) async {
    await _client.rpc('revoke_access_token', params: {'p_token_id': id});
  }

  @override
  Future<TokenRedeemResult> redeemToken({
    required String token,
    required String doctorId,
  }) async {
    try {
      final res = await _client.rpc(
        'redeem_access_token',
        params: {'p_token': token.trim().toUpperCase()},
      );
      final map = Map<String, Object?>.from(res as Map);
      if (map['ok'] != true) {
        return TokenRedeemResult.failure(
          (map['error'] ?? 'Invalid or expired token.') as String,
          locked: map['locked'] == true,
        );
      }
      final grant = TokenGrant(
        tokenId: map['token_id'].toString(),
        patientId: map['patient_id'].toString(),
        patientName: map['patient_name'] as String,
        expiresAt: DateTime.parse(map['expires_at'] as String),
        remainingSeconds: (map['remaining_seconds'] as num).toInt(),
      );
      return TokenRedeemResult.success(grant);
    } catch (e) {
      return TokenRedeemResult.failure(friendlyErrorMessage(e));
    }
  }

  @override
  Future<TokenStatus> checkTokenStatus(String tokenId) async {
    final res = await _client.rpc(
      'check_token_status',
      params: {'p_token_id': tokenId},
    );
    final map = Map<String, Object?>.from(res as Map);
    return TokenStatus(
      active: map['active'] == true,
      remainingSeconds: (map['remaining_seconds'] as num?)?.toInt() ?? 0,
    );
  }
}
