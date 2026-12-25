import '../../database/db_helper.dart';
import '../../models/reading.dart';
import '../reading_repository.dart';

/// Local SQLite implementation of [ReadingRepository].
class SqliteReadingRepository implements ReadingRepository {
  final DbHelper _db;

  SqliteReadingRepository({DbHelper? db}) : _db = db ?? DbHelper.instance;

  @override
  Future<List<Reading>> getReadings(String userId, String type) =>
      _db.getReadings(int.parse(userId), type);

  @override
  Future<String> addReading({
    required String userId,
    required String type,
    required double value,
    double? value2,
    required DateTime date,
  }) async {
    final id = await _db.insertReading(
      userId: int.parse(userId),
      type: type,
      value: value,
      value2: value2,
      date: date,
    );
    return id.toString();
  }

  @override
  Future<void> deleteReading(String id) => _db.deleteReading(int.parse(id));

  @override
  Future<void> addSampleReadings(String userId, String type) =>
      _db.insertSampleReadings(int.parse(userId), type);
}
