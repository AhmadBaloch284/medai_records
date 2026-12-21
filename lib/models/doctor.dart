import 'report.dart';

class Doctor {
  final int id;
  final String name;
  final String specialty;
  final String email;

  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    required this.email,
  });

  factory Doctor.fromMap(Map<String, Object?> m) => Doctor(
        id: m['id'] as int,
        name: m['name'] as String,
        specialty: (m['specialty'] ?? 'General Physician') as String,
        email: m['email'] as String,
      );

  /// Name with a "Dr." prefix (doctors who sign up may not type it).
  String get displayName =>
      RegExp(r'^dr\.?\s', caseSensitive: false).hasMatch(name)
          ? name
          : 'Dr. $name';

  /// Report categories this doctor's specialty can treat.
  List<String> get categories => categoriesForSpecialty(specialty);

  @override
  bool operator ==(Object other) => other is Doctor && other.id == id;

  @override
  int get hashCode => id;
}

List<String> categoriesForSpecialty(String specialty) {
  switch (specialty) {
    case 'Cardiologist':
      return ['Heart', 'Blood Pressure'];
    case 'Endocrinologist':
      return ['Sugar'];
    case 'General Physician':
      return ['Blood Pressure'];
    default:
      return [];
  }
}

/// Doctors whose specialty matches the patient's report categories,
/// best match first. If nothing matches, all doctors are returned.
List<Doctor> suggestDoctors(List<Doctor> doctors, List<Report> reports) {
  final counts = <String, int>{};
  for (final r in reports) {
    counts[r.category] = (counts[r.category] ?? 0) + 1;
  }
  int score(Doctor d) =>
      d.categories.fold(0, (sum, c) => sum + (counts[c] ?? 0));

  final matched = doctors.where((d) => score(d) > 0).toList()
    ..sort((a, b) => score(b).compareTo(score(a)));
  return matched.isEmpty ? doctors : matched;
}
