import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../config/storage_constants.dart';
import '../../models/report.dart';
import '../../utils/encrypted_file_cache.dart';
import '../../utils/network_errors.dart';
import '../../utils/offline_cache.dart';
import '../report_repository.dart';

/// Cloud Supabase implementation of [ReportRepository].
///
/// - PDF files live in a PRIVATE Storage bucket (`reports/<userId>/...`).
/// - Metadata lives in the Postgres `reports` table protected by RLS.
/// - Downloads use short-lived signed URLs (60 seconds).
/// - Downloaded PDFs are cached locally **encrypted with AES-256-GCM** (key
///   kept in `flutter_secure_storage`). Temporary decrypted copies are deleted
///   on startup and logout.
class SupabaseReportRepository implements ReportRepository {
  final sb.SupabaseClient _client;
  final EncryptedFileCache _encryptedCache;

  SupabaseReportRepository({
    sb.SupabaseClient? client,
    EncryptedFileCache? encryptedCache,
  })  : _client = client ?? sb.Supabase.instance.client,
        _encryptedCache = encryptedCache ?? EncryptedFileCache.instance;

  String _cacheKey(String userId) => 'reports_$userId';

  String _reportCacheId(Report report) =>
      report.id ?? report.storagePath ?? report.title;

  @override
  Future<List<Report>> getReports(String userId) async {
    try {
      final rows = await _client
          .from('reports')
          .select('id, title, category, storage_path, uploaded_at')
          .eq('user_id', userId)
          .order('uploaded_at', ascending: false);

      final list = rows
          .map((m) => Report.fromMap(Map<String, Object?>.from(m)))
          .toList();
      await OfflineCache.writeList(
        _cacheKey(userId),
        [for (final r in list) r.toJson()],
      );
      return list;
    } catch (e) {
      if (isOfflineError(e)) {
        final cached = await OfflineCache.readList(_cacheKey(userId));
        if (cached != null) {
          return cached.map(Report.fromMap).toList();
        }
      }
      rethrow;
    }
  }

  @override
  Future<String> addReport({
    required String userId,
    required String title,
    required String category,
    required String filePath,
  }) async {
    final safeName = p
        .basename(filePath)
        .replaceAll(RegExp(r'[^a-zA-Z0-9._\-]'), '_');
    final storagePath =
        '$userId/${DateTime.now().millisecondsSinceEpoch}_$safeName';

    final bucket = _client.storage.from(kReportsBucket);
    await bucket.upload(
      storagePath,
      File(filePath),
      fileOptions: const sb.FileOptions(contentType: 'application/pdf'),
    );

    try {
      final inserted = await _client
          .from('reports')
          .insert({
            'user_id': userId,
            'title': title,
            'category': category,
            'storage_path': storagePath,
          })
          .select('id')
          .single();
      return inserted['id'].toString();
    } catch (e) {
      // Roll back the uploaded file so no orphan remains in Storage.
      try {
        await bucket.remove([storagePath]);
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<String?> getLocalFilePath(Report report) async {
    final storagePath = report.storagePath;
    if (storagePath == null || storagePath.isEmpty) return report.filePath;

    final cacheId = _reportCacheId(report);

    try {
      // Create a short-lived signed URL (expires in 60 seconds).
      final signedUrl = await _client.storage
          .from(kReportsBucket)
          .createSignedUrl(storagePath, 60);

      final httpClient = HttpClient();
      final List<int> bytes;
      try {
        final request = await httpClient.getUrl(Uri.parse(signedUrl));
        final response = await request.close();
        if (response.statusCode != 200) {
          throw HttpException('Download failed (${response.statusCode})');
        }
        final chunks = <int>[];
        await for (final chunk in response) {
          chunks.addAll(chunk);
        }
        bytes = chunks;
      } finally {
        httpClient.close();
      }

      // Encrypt immediately at rest (AES-256-GCM) before saving to cache.
      await _encryptedCache.writeEncryptedBytes(cacheId, bytes);
      return await _encryptedCache.writeTempViewFile(cacheId);
    } catch (e) {
      // If offline, decrypt the previously cached encrypted copy if present.
      if (isOfflineError(e) &&
          await _encryptedCache.hasEncryptedFile(cacheId)) {
        return await _encryptedCache.writeTempViewFile(cacheId);
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteReport(Report report) async {
    final storagePath = report.storagePath;
    if (storagePath != null && storagePath.isNotEmpty) {
      await _client.storage
          .from(kReportsBucket)
          .remove([storagePath]);
    }
    if (report.id != null) {
      await _client.from('reports').delete().eq('id', report.id!);
    }
    await _encryptedCache.deleteFile(_reportCacheId(report));
    try {
      final path = report.filePath;
      if (path != null && File(path).existsSync()) {
        await File(path).delete();
      }
    } catch (_) {}
  }
}
