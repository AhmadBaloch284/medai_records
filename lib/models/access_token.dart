/// A token a patient creates to give one doctor temporary access.
class AccessToken {
  final int id;
  final String token;
  final int patientId;
  final int doctorId;
  final DateTime expiresAt;

  const AccessToken({
    required this.id,
    required this.token,
    required this.patientId,
    required this.doctorId,
    required this.expiresAt,
  });

  factory AccessToken.fromMap(Map<String, Object?> m) => AccessToken(
        id: m['id'] as int,
        token: m['token'] as String,
        patientId: m['patient_id'] as int,
        doctorId: m['doctor_id'] as int,
        expiresAt: DateTime.parse(m['expires_at'] as String),
      );
}

/// What a doctor receives after entering a valid token.
class TokenGrant {
  final int tokenId;
  final int patientId;
  final String patientName;
  final DateTime expiresAt;

  const TokenGrant({
    required this.tokenId,
    required this.patientId,
    required this.patientName,
    required this.expiresAt,
  });
}

String formatRemaining(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final s = d.isNegative ? Duration.zero : d;
  return '${two(s.inHours)}:${two(s.inMinutes % 60)}:${two(s.inSeconds % 60)}';
}
