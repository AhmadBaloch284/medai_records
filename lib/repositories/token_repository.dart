import '../models/access_token.dart';

/// Contract for creating, checking, redeeming, and revoking share tokens.
abstract class TokenRepository {
  Future<AccessToken> createToken({
    required String patientId,
    required String doctorId,
    required int hours,
  });

  Future<AccessToken?> getActiveToken(String patientId, String doctorId);

  Future<void> revokeToken(String id);

  Future<TokenRedeemResult> redeemToken({
    required String token,
    required String doctorId,
  });

  Future<TokenStatus> checkTokenStatus(String tokenId);
}
