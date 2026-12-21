import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class Report {
  final int? id;
  final String title;
  final String category;
  final DateTime date;
  final String? filePath;

  const Report({
    this.id,
    required this.title,
    required this.category,
    required this.date,
    this.filePath,
  });

  factory Report.fromMap(Map<String, Object?> m) => Report(
        id: m['id'] as int?,
        title: m['title'] as String,
        category: m['category'] as String,
        date: DateTime.parse(m['uploaded_at'] as String),
        filePath: m['file_path'] as String?,
      );
}

const kCategories = ['Heart', 'Blood Pressure', 'Sugar'];

const kCatIcons = {
  'Heart': LucideIcons.heart,
  'Blood Pressure': LucideIcons.gauge,
  'Sugar': LucideIcons.droplet,
};

const kCatColors = {
  'Heart': Color(0xFFE11D48),
  'Blood Pressure': Color(0xFF2563EB),
  'Sugar': Color(0xFFF59E0B),
};

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
