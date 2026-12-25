import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/models/doctor.dart';
import 'package:medai_records/models/report.dart';

void main() {
  final cardiologist = const Doctor(
    id: '1',
    name: 'Ayesha Khan',
    specialty: 'Cardiologist',
    email: 'ayesha@medai.com',
  );
  final endocrinologist = const Doctor(
    id: '2',
    name: 'Dr. Sara Malik',
    specialty: 'Endocrinologist',
    email: 'sara@medai.com',
  );
  final gp = const Doctor(
    id: '3',
    name: 'Bilal Ahmed',
    specialty: 'General Physician',
    email: 'bilal@medai.com',
  );
  final neurologist = const Doctor(
    id: '4',
    name: 'Omar Farooq',
    specialty: 'Neurologist',
    email: 'omar@medai.com',
  );

  Report makeReport(String category) => Report(
        title: '$category report',
        category: category,
        date: DateTime(2026, 1, 1),
      );

  group('Doctor & categoriesForSpecialty', () {
    test('adds Dr. prefix only when missing', () {
      expect(cardiologist.displayName, 'Dr. Ayesha Khan');
      expect(endocrinologist.displayName, 'Dr. Sara Malik');
    });

    test('maps specialties to expected categories', () {
      expect(categoriesForSpecialty('Cardiologist'), ['Heart', 'Blood Pressure']);
      expect(categoriesForSpecialty('Endocrinologist'), ['Sugar']);
      expect(categoriesForSpecialty('General Physician'), ['Blood Pressure']);
      expect(categoriesForSpecialty('Neurologist'), isEmpty);
    });
  });

  group('suggestDoctors', () {
    test('ranks doctors with more matching reports first', () {
      final doctors = [gp, endocrinologist, cardiologist, neurologist];
      final reports = [
        makeReport('Heart'),
        makeReport('Blood Pressure'),
        makeReport('Sugar'),
      ];

      final suggested = suggestDoctors(doctors, reports);
      // Cardiologist matches 2 (Heart + BP), GP & Endocrinologist match 1 each,
      // Neurologist matches 0 so is excluded.
      expect(suggested.first, cardiologist);
      expect(suggested, containsAll([cardiologist, gp, endocrinologist]));
      expect(suggested, isNot(contains(neurologist)));
    });

    test('returns all doctors when there are no reports or no matches', () {
      final doctors = [gp, neurologist];
      expect(suggestDoctors(doctors, []), doctors);
      expect(suggestDoctors([neurologist], [makeReport('Heart')]), [neurologist]);
    });
  });
}
