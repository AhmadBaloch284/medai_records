import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../models/reading.dart';
import '../../utils/network_errors.dart';
import '../../utils/offline_cache.dart';
import '../reading_repository.dart';

/// Cloud Supabase implementation of [ReadingRepository].
class SupabaseReadingRepository implements ReadingRepository {
  final sb.SupabaseClient _client;

  SupabaseReadingRepository({sb.SupabaseClient? client})
      : _client = client ?? sb.Supabase.instance.client;

  String _cacheKey(String userId, String type) => 'readings_${userId}_$type';

  @override
  Future<List<Reading>> getReadings(String userId, String type) async {
    try {
      final rows = await _client
          .from('readings')
          .select('id, type, value, value2, recorded_at')
          .eq('user_id', userId)
          .eq('type', type)
          .order('recorded_at', ascending: true);

      final list = rows
          .map((m) => Reading.fromMap(Map<String, Object?>.from(m)))
          .toList();
      await OfflineCache.writeList(
        _cacheKey(userId, type),
        [for (final r in list) r.toJson()],
      );
      return list;
    } catch (e) {
      if (isOfflineError(e)) {
        final cached = await OfflineCache.readList(_cacheKey(userId, type));
        if (cached != null) {
          return cached.map(Reading.fromMap).toList();
        }
      }
      rethrow;
    }
  }

  @override
  Future<String> addReading({
    required String userId,
    required String type,
    required double value,
    double? value2,
    required DateTime date,
  }) async {
    final row = await _client
        .from('readings')
        .insert({
          'user_id': userId,
          'type': type,
          'value': value,
          'value2': value2,
          'recorded_at': date.toUtc().toIso8601String(),
        })
        .select('id')
        .single();
    return row['id'].toString();
  }

  @override
  Future<void> deleteReading(String id) async {
    await _client.from('readings').delete().eq('id', id);
  }

  @override
  Future<void> addSampleReadings(String userId, String type) async {
    final values = {
      'Heart': [78.0, 76.0, 80.0, 74.0, 72.0, 71.0],
      'Blood Pressure': [138.0, 135.0, 142.0, 130.0, 128.0, 126.0],
      'Sugar': [165.0, 158.0, 170.0, 150.0, 142.0, 138.0],
    }[type]!;
    final diastolic = [90.0, 88.0, 92.0, 85.0, 84.0, 82.0];
    final now = DateTime.now().toUtc();
    final rows = [
      for (var i = 0; i < values.length; i++)
        {
          'user_id': userId,
          'type': type,
          'value': values[i],
          'value2': type == 'Blood Pressure' ? diastolic[i] : null,
          'recorded_at': now
              .subtract(Duration(days: (values.length - 1 - i) * 30))
              .toIso8601String(),
        },
    ];
    await _client.from('readings').insert(rows);
  }
}
