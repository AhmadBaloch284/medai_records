import '../models/report.dart';

/// Contract for storing, listing, downloading, and deleting medical PDFs.
abstract class ReportRepository {
  /// Returns all reports for [userId], newest first.
  Future<List<Report>> getReports(String userId);

  Future<String> addReport({
    required String userId,
    required String title,
    required String category,
    required String filePath,
  });

  /// Returns a local file path to open [report] in the PDF viewer.
  /// Cloud implementations download via a short-lived signed URL.
  Future<String?> getLocalFilePath(Report report);

  Future<void> deleteReport(Report report);
}
