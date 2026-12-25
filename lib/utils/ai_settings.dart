import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persists the simple user preference: "Use AI classification (online)".
///
/// Default is `true` (ON), and the app works fully when set to `false` (OFF).
class AiSettings {
  AiSettings._();

  static const bool defaultOnlineEnabled = true;

  static Future<File> _settingsFile() async {
    final base = await getApplicationSupportDirectory();
    if (!base.existsSync()) {
      await base.create(recursive: true);
    }
    return File(p.join(base.path, 'medicare_ai_settings.json'));
  }

  static Future<bool> isOnlineClassificationEnabled() async {
    try {
      final file = await _settingsFile();
      if (!file.existsSync()) return defaultOnlineEnabled;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map && decoded['use_online_ai'] is bool) {
        return decoded['use_online_ai'] as bool;
      }
      return defaultOnlineEnabled;
    } catch (_) {
      return defaultOnlineEnabled;
    }
  }

  static Future<void> setOnlineClassificationEnabled(bool enabled) async {
    try {
      final file = await _settingsFile();
      await file.writeAsString(
        jsonEncode({'use_online_ai': enabled}),
        flush: true,
      );
    } catch (_) {
      // Best-effort preference save; never crash the app.
    }
  }
}
