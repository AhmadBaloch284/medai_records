import '../../database/db_helper.dart';
import '../../models/doctor.dart';
import '../doctor_repository.dart';

/// Local SQLite implementation of [DoctorRepository].
class SqliteDoctorRepository implements DoctorRepository {
  final DbHelper _db;

  SqliteDoctorRepository({DbHelper? db}) : _db = db ?? DbHelper.instance;

  @override
  Future<List<Doctor>> getDoctors() => _db.getDoctors();
}
