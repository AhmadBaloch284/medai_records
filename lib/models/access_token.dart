/// A token a patient creates to give one doctor temporary access.
class AccessToken {
  final String id;

  /// Plaintext 6-character code.
  ///
  /// With Supabase, the server stores ONLY a SHA-256 hash of the token, so
  /// this is returned once when created and is `null` when fetched later.
  final String? token;

  final String patientId;
  final String doctorId;
  final DateTime expiresAt;

  /// Seconds remaining calculated by the server (`now()`), so the UI does not
  /// depend on the phone's clock.
  final int? remainingSeconds;

  const AccessToken({
    required this.id,
    this.token,
    required this.patientId,
    required this.doctorId,
    required this.expiresAt,
    this.remainingSeconds,
  });

  factory AccessToken.fromMap(Map<String, Object?> m) {
    final expires = DateTime.parse(m['expires_at'] as String);
    final serverSeconds = m['remaining_seconds'];
    return AccessToken(
      id: m['id'].toString(),
      token: m['token'] as String?,
      patientId: m['patient_id'].toString(),
      doctorId: m['doctor_id'].toString(),
      expiresAt: expires,
      remainingSeconds: serverSeconds is num
          ? serverSeconds.toInt()
          : expires.difference(DateTime.now()).inSeconds.clamp(0, 86400),
    );
  }
}

/// What a doctor receives after entering a valid token.
class TokenGrant {
  final String tokenId;
  final String patientId;
  final String patientName;
  final DateTime expiresAt;

  /// Authoritative remaining seconds computed by the server.
  final int remainingSeconds;

  const TokenGrant({
    required this.tokenId,
    required this.patientId,
    required this.patientName,
    required this.expiresAt,
    required this.remainingSeconds,
  });
}

/// Result returned when a doctor attempts to redeem a token.
class TokenRedeemResult {
  final TokenGrant? grant;
  final String? error;
  final bool locked;

  const TokenRedeemResult.success(this.grant)
      : error = null,
        locked = false;

  const TokenRedeemResult.failure(this.error, {this.locked = false})
      : grant = null;
}

/// Result of re-checking an active token against the server.
class TokenStatus {
  final bool active;
  final int remainingSeconds;

  const TokenStatus({
    required this.active,
    required this.remainingSeconds,
  });
}

String formatRemaining(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final s = d.isNegative ? Duration.zero : d;
  return '${two(s.inHours)}:${two(s.inMinutes % 60)}:${two(s.inSeconds % 60)}';
}
