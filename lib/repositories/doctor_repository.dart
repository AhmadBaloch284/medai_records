import '../models/doctor.dart';

/// Contract for listing available doctors.
abstract class DoctorRepository {
  Future<List<Doctor>> getDoctors();
}
