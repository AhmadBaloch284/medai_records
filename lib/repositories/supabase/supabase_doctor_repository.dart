import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../models/doctor.dart';
import '../../utils/network_errors.dart';
import '../../utils/offline_cache.dart';
import '../doctor_repository.dart';

/// Cloud Supabase implementation of [DoctorRepository].
class SupabaseDoctorRepository implements DoctorRepository {
  final sb.SupabaseClient _client;

  SupabaseDoctorRepository({sb.SupabaseClient? client})
      : _client = client ?? sb.Supabase.instance.client;

  static const _cacheKey = 'doctors_list';

  @override
  Future<List<Doctor>> getDoctors() async {
    try {
      final rows = await _client
          .from('profiles')
          .select('id, name, specialty, email')
          .eq('role', 'Doctor')
          .order('name', ascending: true);

      final list = rows
          .map((m) => Doctor.fromMap(Map<String, Object?>.from(m)))
          .toList();
      await OfflineCache.writeList(
        _cacheKey,
        [for (final d in list) d.toJson()],
      );
      return list;
    } catch (e) {
      if (isOfflineError(e)) {
        final cached = await OfflineCache.readList(_cacheKey);
        if (cached != null) {
          return cached.map(Doctor.fromMap).toList();
        }
      }
      rethrow;
    }
  }
}
