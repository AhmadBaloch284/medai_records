/// Represents a logged-in Patient or Doctor account.
///
/// IDs are Strings so the app works cleanly with both UUIDs (Supabase Auth)
/// and integer IDs (legacy local SQLite fallback).
/// Password hashes are intentionally excluded so they never leave the
/// repository/database layer.
class AppUser {
  final String id;
  final String name;
  final String email;
  final String role; // 'Patient' or 'Doctor'
  final int? age;
  final String? specialty;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.age,
    this.specialty,
  });

  bool get isDoctor => role == 'Doctor';

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'age': age,
        'specialty': specialty,
      };

  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
        id: m['id'].toString(),
        name: m['name'] as String,
        email: m['email'] as String,
        role: m['role'] as String,
        age: m['age'] is int ? m['age'] as int : int.tryParse('${m['age']}'),
        specialty: m['specialty'] as String?,
      );
}
