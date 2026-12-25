import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/app_user.dart';
import '../models/report.dart';
import '../repositories/reading_repository.dart';
import '../repositories/report_repository.dart';
import 'encrypted_file_cache.dart';

/// Builds a ZIP backup containing:
///   - `profile.json`   (account info, no password)
///   - `readings.json`  (all Heart / Blood Pressure / Sugar readings)
///   - `reports.json`   (report metadata)
///   - `reports/*.pdf`  (downloaded PDF files)
///
/// Then opens the phone's Share sheet so the user can save or send it.
Future<int> exportUserDataZip({
  required AppUser user,
  required ReportRepository reportRepo,
  required ReadingRepository readingRepo,
}) async {
  final archive = Archive();

  void addJson(String filename, Object data) {
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
    archive.addFile(ArchiveFile(filename, bytes.length, bytes));
  }

  addJson('profile.json', user.toJson());

  final allReadings = <Map<String, Object?>>[];
  for (final type in kCategories) {
    final list = await readingRepo.getReadings(user.id, type);
    for (final r in list) {
      allReadings.add(r.toJson());
    }
  }
  addJson('readings.json', allReadings);

  final reports = await reportRepo.getReports(user.id);
  addJson('reports.json', [for (final r in reports) r.toJson()]);

  var pdfCount = 0;
  for (final r in reports) {
    try {
      final path = await reportRepo.getLocalFilePath(r);
      if (path != null && File(path).existsSync()) {
        final bytes = await File(path).readAsBytes();
        final safeTitle =
            r.title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\s]'), '_').trim();
        final entryName =
            'reports/${safeTitle.isEmpty ? 'report' : safeTitle}_${pdfCount + 1}.pdf';
        archive.addFile(ArchiveFile(entryName, bytes.length, bytes));
        pdfCount++;
      }
    } catch (_) {
      // Skip individual PDFs that fail to download so the rest still exports.
    }
  }

  final zipBytes = ZipEncoder().encode(archive);
  // Remove temporary decrypted PDFs right after reading them into the ZIP.
  await EncryptedFileCache.instance.clearTempViews();

  final tempDir = await getTemporaryDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final zipFile = File(p.join(tempDir.path, 'medicare_backup_$stamp.zip'));
  await zipFile.writeAsBytes(zipBytes, flush: true);

  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(zipFile.path, mimeType: 'application/zip')],
      subject: 'MediCare Data Backup',
    ),
  );
  return pdfCount;
}
