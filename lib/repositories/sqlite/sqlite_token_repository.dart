import '../../database/db_helper.dart';
import '../../models/access_token.dart';
import '../token_repository.dart';

/// Local SQLite implementation of [TokenRepository].
class SqliteTokenRepository implements TokenRepository {
  final DbHelper _db;

  SqliteTokenRepository({DbHelper? db}) : _db = db ?? DbHelper.instance;

  @override
  Future<AccessToken> createToken({
    required String patientId,
    required String doctorId,
    required int hours,
  }) {
    return _db.createToken(
      patientId: int.parse(patientId),
      doctorId: int.parse(doctorId),
      hours: hours,
    );
  }

  @override
  Future<AccessToken?> getActiveToken(String patientId, String doctorId) =>
      _db.getActiveToken(int.parse(patientId), int.parse(doctorId));

  @override
  Future<void> revokeToken(String id) => _db.revokeToken(int.parse(id));

  @override
  Future<TokenRedeemResult> redeemToken({
    required String token,
    required String doctorId,
  }) async {
    final grant = await _db.redeemToken(
      token: token,
      doctorId: int.parse(doctorId),
    );
    if (grant == null) {
      return const TokenRedeemResult.failure(
        'Invalid or expired token. Ask the patient for a new one.',
      );
    }
    return TokenRedeemResult.success(grant);
  }

  @override
  Future<TokenStatus> checkTokenStatus(String tokenId) async {
    final active = await _db.isTokenActive(int.parse(tokenId));
    return TokenStatus(active: active, remainingSeconds: active ? 60 : 0);
  }
}
