import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'encrypted_file_cache.dart';

/// Tiny JSON cache on the phone so users can still view already-loaded
/// reports, readings, and doctors when offline.
///
/// Cleared automatically on logout and account deletion.
class OfflineCache {
  OfflineCache._();

  static Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'medicare_cache'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<Directory> pdfCacheDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, 'medicare_pdfs'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String _safeKey(String key) =>
      key.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');

  static Future<void> writeList(
    String key,
    List<Map<String, Object?>> items,
  ) async {
    try {
      final dir = await _cacheDir();
      final file = File(p.join(dir.path, '${_safeKey(key)}.json'));
      await file.writeAsString(jsonEncode(items));
    } catch (_) {
      // Caching is best-effort; never crash the app over a cache write.
    }
  }

  static Future<List<Map<String, Object?>>?> readList(String key) async {
    try {
      final dir = await _cacheDir();
      final file = File(p.join(dir.path, '${_safeKey(key)}.json'));
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((m) => m.cast<String, Object?>())
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearAll({bool deleteEncryptionKey = false}) async {
    try {
      final dir = await _cacheDir();
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
    try {
      final pdfs = await pdfCacheDir();
      if (pdfs.existsSync()) {
        await pdfs.delete(recursive: true);
      }
    } catch (_) {}
    await EncryptedFileCache.instance.clearAll(deleteKey: deleteEncryptionKey);
  }
}
