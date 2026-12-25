import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/report.dart';
import '../theme/app_theme.dart';
import '../utils/reading_extractor.dart';
import '../utils/report_classifier.dart';

/// Confirmed result returned when the user reviews AI extraction and taps Save.
class ConfirmedReportUpload {
  final String category;
  final DateTime date;
  final List<ConfirmedReading> readingsToSave;

  const ConfirmedReportUpload({
    required this.category,
    required this.date,
    required this.readingsToSave,
  });
}

class ConfirmedReading {
  final String type; // Heart, Blood Pressure, Sugar
  final double value;
  final double? value2;
  final DateTime date;

  const ConfirmedReading({
    required this.type,
    required this.value,
    this.value2,
    required this.date,
  });
}

/// Review screen shown after PDF text extraction / OCR.
/// Never saves extracted readings silently — the user can edit, uncheck, or
/// change the predicted category before saving.
class ReportReviewScreen extends StatefulWidget {
  final String title;
  final ClassificationResult classification;
  final ExtractionResult extraction;
  final bool usedOcr;

  const ReportReviewScreen({
    super.key,
    required this.title,
    required this.classification,
    required this.extraction,
    required this.usedOcr,
  });

  @override
  State<ReportReviewScreen> createState() => _ReportReviewScreenState();
}

class _EditableReading {
  final ExtractedReading source;
  bool selected;
  final TextEditingController v1;
  final TextEditingController v2;

  _EditableReading(this.source)
      : selected = source.saveableToTrends,
        v1 = TextEditingController(
          text: source.value == source.value.roundToDouble()
              ? source.value.toInt().toString()
              : source.value.toString(),
        ),
        v2 = TextEditingController(
          text: source.value2 == null
              ? ''
              : (source.value2 == source.value2!.roundToDouble()
                  ? source.value2!.toInt().toString()
                  : source.value2!.toString()),
        );

  void dispose() {
    v1.dispose();
    v2.dispose();
  }
}

class _ReportReviewScreenState extends State<ReportReviewScreen> {
  String? _category;
  late DateTime _date;
  late final List<_EditableReading> _items;
  late final List<ExtractedReading> _referenceNotes;

  @override
  void initState() {
    super.initState();
    _category = widget.classification.needsUserChoice
        ? null
        : widget.classification.category;
    _date = widget.extraction.reportDate ?? DateTime.now();
    _items = widget.extraction.readings
        .where((r) => r.saveableToTrends)
        .map(_EditableReading.new)
        .toList();
    _referenceNotes = widget.extraction.readings
        .where((r) => !r.saveableToTrends)
        .toList();
  }

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _confirm() {
    if (_category == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.error,
          content: Text('Please choose a category for this report.'),
        ),
      );
      return;
    }

    final toSave = <ConfirmedReading>[];
    for (final item in _items) {
      if (!item.selected) continue;
      final v1 = double.tryParse(item.v1.text.trim());
      if (v1 == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Please enter a valid number for ${item.source.label}.'),
          ),
        );
        return;
      }
      double? v2;
      if (item.source.type == 'Blood Pressure') {
        v2 = double.tryParse(item.v2.text.trim());
        if (v2 == null || v2 >= v1) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppColors.error,
              content: Text('Diastolic must be a valid number lower than systolic.'),
            ),
          );
          return;
        }
      }
      toSave.add(ConfirmedReading(
        type: item.source.type,
        value: v1,
        value2: v2,
        date: _date,
      ));
    }

    Navigator.pop(
      context,
      ConfirmedReportUpload(
        category: _category!,
        date: _date,
        readingsToSave: toSave,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cls = widget.classification;
    final pct = (cls.confidence * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review AI Findings'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---------- File & Extraction method ----------
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      widget.usedOcr ? LucideIcons.scanText : LucideIcons.fileText,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.usedOcr
                          ? 'Scanned PDF — text read using on-device OCR'
                          : 'Text extracted directly from PDF (offline)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textGrey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ---------- Category & Confidence ----------
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.sparkles,
                        size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Report Category',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: (cls.source == 'gemini'
                                ? Colors.indigo
                                : AppColors.textGrey)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        cls.source == 'gemini'
                            ? 'Gemini AI'
                            : 'Offline Keywords',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: cls.source == 'gemini'
                              ? Colors.indigo.shade700
                              : AppColors.textGrey,
                        ),
                      ),
                    ),
                    if (cls.category != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (cls.needsUserChoice
                                  ? Colors.orange
                                  : AppColors.primary)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$pct% confidence',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cls.needsUserChoice
                                ? Colors.orange.shade800
                                : AppColors.primaryDark,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (cls.needsUserChoice)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Text(
                      cls.category == null
                          ? 'We could not detect a category from the text. Please choose one below.'
                          : 'Confidence is low (${cls.category}, $pct%). Please confirm or choose the right category.',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in kCategories)
                      ChoiceChip(
                        avatar: Icon(
                          kCatIcons[c],
                          size: 16,
                          color: _category == c ? Colors.white : kCatColors[c],
                        ),
                        label: Text(c),
                        selected: _category == c,
                        selectedColor: kCatColors[c],
                        labelStyle: TextStyle(
                          color:
                              _category == c ? Colors.white : AppColors.textDark,
                        ),
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ],
                ),
                if (cls.reason != null && cls.reason!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(LucideIcons.info,
                          size: 15, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Reason: ${cls.reason!}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (cls.matchedTerms.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Matched terms: ${cls.matchedTerms.take(6).join(', ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textGrey,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ---------- Extracted Readings ----------
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'We found these values',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Review or edit before saving to your Health Trends.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(LucideIcons.calendar, size: 18),
                  label: Text(
                    widget.extraction.reportDate != null
                        ? 'Detected date: ${formatDate(_date)} (tap to change)'
                        : 'Report date: ${formatDate(_date)} (tap to change)',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                const SizedBox(height: 12),
                if (_items.isEmpty && _referenceNotes.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No Heart Rate, Blood Pressure, Blood Sugar, or HbA1c values were detected. You can still save the PDF report and enter readings manually later.',
                      style: TextStyle(color: AppColors.textGrey, fontSize: 13),
                    ),
                  ),
                for (final item in _items) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: item.selected,
                        activeColor: AppColors.primary,
                        onChanged: (v) =>
                            setState(() => item.selected = v ?? false),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item.source.label} (${item.source.unit})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'From: "${item.source.rawMatch}"',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textGrey,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (item.source.type == 'Blood Pressure')
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: item.v1,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: const InputDecoration(
                                        labelText: 'Systolic',
                                        isDense: true,
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: item.v2,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: const InputDecoration(
                                        labelText: 'Diastolic',
                                        isDense: true,
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              TextField(
                                controller: item.v1,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                  labelText: item.source.unit,
                                  isDense: true,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                for (final note in _referenceNotes)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Detected ${note.label}: ${note.value}${note.unit} (reference lab value — kept in the PDF report).',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          ElevatedButton.icon(
            onPressed: _confirm,
            icon: const Icon(LucideIcons.check),
            label: const Text('Confirm & Save Report'),
          ),
        ],
      ),
    );
  }
}
