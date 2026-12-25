import 'dart:io';
import '../../database/db_helper.dart';
import '../../models/report.dart';
import '../report_repository.dart';

/// Local SQLite implementation of [ReportRepository].
class SqliteReportRepository implements ReportRepository {
  final DbHelper _db;

  SqliteReportRepository({DbHelper? db}) : _db = db ?? DbHelper.instance;

  @override
  Future<List<Report>> getReports(String userId) =>
      _db.getReports(int.parse(userId));

  @override
  Future<String> addReport({
    required String userId,
    required String title,
    required String category,
    required String filePath,
  }) async {
    final id = await _db.insertReport(
      userId: int.parse(userId),
      title: title,
      category: category,
      filePath: filePath,
    );
    return id.toString();
  }

  @override
  Future<String?> getLocalFilePath(Report report) async => report.filePath;

  @override
  Future<void> deleteReport(Report report) async {
    try {
      final path = report.filePath;
      if (path != null && File(path).existsSync()) {
        await File(path).delete();
      }
    } catch (_) {}
    if (report.id != null) {
      await _db.deleteReport(int.parse(report.id!));
    }
  }
}
