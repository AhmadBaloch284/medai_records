import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../models/report.dart';
import '../repositories/report_repository.dart';
import '../utils/network_errors.dart';

/// Downloads (if stored in the cloud via short-lived signed URL) and opens a
/// report PDF in the phone's PDF viewer app.
Future<void> openReport(BuildContext context, Report r) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = context.read<ReportRepository>();

  String? path;
  try {
    if (r.storagePath != null && r.storagePath!.isNotEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('Opening report...'),
        ),
      );
    }
    path = await repo.getLocalFilePath(r);
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          friendlyErrorMessage(e, fallback: 'Could not download this report.'),
        ),
      ),
    );
    return;
  }

  if (path == null || !File(path).existsSync()) {
    messenger.showSnackBar(
      const SnackBar(content: Text('This file was not found.')),
    );
    return;
  }
  final result = await OpenFilex.open(path);
  if (result.type != ResultType.done) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No PDF viewer app found on this phone')),
    );
  }
}
