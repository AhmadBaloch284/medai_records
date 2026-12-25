import '../models/reading.dart';

/// Contract for storing, listing, and deleting patient health readings.
abstract class ReadingRepository {
  /// Returns readings of one [type] for [userId], oldest first (for charts).
  Future<List<Reading>> getReadings(String userId, String type);

  Future<String> addReading({
    required String userId,
    required String type,
    required double value,
    double? value2,
    required DateTime date,
  });

  Future<void> deleteReading(String id);

  /// Demo helper: inserts six monthly sample readings ending today.
  Future<void> addSampleReadings(String userId, String type);
}
