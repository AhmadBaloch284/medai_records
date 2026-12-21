import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import '../models/report.dart';

/// Opens a saved report PDF in the phone's PDF viewer app.
Future<void> openReport(BuildContext context, Report r) async {
  final messenger = ScaffoldMessenger.of(context);
  final path = r.filePath;
  if (path == null || !File(path).existsSync()) {
    messenger.showSnackBar(
      const SnackBar(content: Text('This file was not found on the phone')),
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
