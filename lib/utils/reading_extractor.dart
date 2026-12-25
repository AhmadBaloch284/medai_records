/// One health measurement automatically extracted from a PDF report.
class ExtractedReading {
  /// `'Heart'`, `'Blood Pressure'`, `'Sugar'`, or `'HbA1c'` (reference lab).
  final String type;
  final String label;
  final double value;
  final double? value2; // diastolic for Blood Pressure
  final String unit;
  final String rawMatch;

  /// Whether this value can be saved directly to the `readings` table.
  /// (`HbA1c` is shown as a helpful lab note because `readings.type` only
  /// stores `Heart`, `Blood Pressure`, and `Sugar`.)
  bool get saveableToTrends =>
      type == 'Heart' || type == 'Blood Pressure' || type == 'Sugar';

  const ExtractedReading({
    required this.type,
    required this.label,
    required this.value,
    this.value2,
    required this.unit,
    required this.rawMatch,
  });
}

class ExtractionResult {
  final List<ExtractedReading> readings;
  final DateTime? reportDate;

  const ExtractionResult({
    required this.readings,
    this.reportDate,
  });

  bool get isEmpty => readings.isEmpty && reportDate == null;
}

const _monthMap = {
  'jan': 1, 'january': 1,
  'feb': 2, 'february': 2,
  'mar': 3, 'march': 3,
  'apr': 4, 'april': 4,
  'may': 5,
  'jun': 6, 'june': 6,
  'jul': 7, 'july': 7,
  'aug': 8, 'august': 8,
  'sep': 9, 'sept': 9, 'september': 9,
  'oct': 10, 'october': 10,
  'nov': 11, 'november': 11,
  'dec': 12, 'december': 12,
};

DateTime? _validDate(int year, int month, int day) {
  if (year < 2000 || year > DateTime.now().year + 1) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final d = DateTime(year, month, day);
  if (d.year != year || d.month != month || d.day != day) return null;
  if (d.isAfter(DateTime.now().add(const Duration(days: 1)))) return null;
  return d;
}

/// Attempts to parse the first plausible report date inside [text].
DateTime? extractReportDate(String text) {
  // 1. ISO: 2026-03-14
  final iso = RegExp(r'\b(20\d{2})[-/](0?[1-9]|1[0-2])[-/](0?[1-9]|[12]\d|3[01])\b')
      .firstMatch(text);
  if (iso != null) {
    final d = _validDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
    if (d != null) return d;
  }

  // 2. Named month: 14 Mar 2026 or 14 March 2026
  final dmy = RegExp(
    r'\b(0?[1-9]|[12]\d|3[01])\s+([A-Za-z]{3,9})\,?\s+(20\d{2})\b',
  ).firstMatch(text);
  if (dmy != null) {
    final month = _monthMap[dmy.group(2)!.toLowerCase()];
    if (month != null) {
      final d = _validDate(int.parse(dmy.group(3)!), month, int.parse(dmy.group(1)!));
      if (d != null) return d;
    }
  }

  // 3. Named month: March 14, 2026
  final mdy = RegExp(
    r'\b([A-Za-z]{3,9})\s+(0?[1-9]|[12]\d|3[01])\,?\s+(20\d{2})\b',
  ).firstMatch(text);
  if (mdy != null) {
    final month = _monthMap[mdy.group(1)!.toLowerCase()];
    if (month != null) {
      final d = _validDate(int.parse(mdy.group(3)!), month, int.parse(mdy.group(2)!));
      if (d != null) return d;
    }
  }

  // 4. Numeric DD/MM/YYYY or DD-MM-YYYY
  final slash = RegExp(
    r'\b(0?[1-9]|[12]\d|3[01])[-/](0?[1-9]|1[0-2])[-/](20\d{2})\b',
  ).firstMatch(text);
  if (slash != null) {
    final d = _validDate(
      int.parse(slash.group(3)!),
      int.parse(slash.group(2)!),
      int.parse(slash.group(1)!),
    );
    if (d != null) return d;
  }

  return null;
}

/// Extracts common clinical readings tied to test names and units using regex.
/// Values are NEVER saved silently — always shown to the user to review/edit.
ExtractionResult extractReadingsFromText(String text) {
  final results = <ExtractedReading>[];
  final reportDate = extractReportDate(text);

  // 1. Heart rate (bpm)
  final hrMatch = RegExp(
    r'(?:resting\s+)?(?:heart\s+rate|hr|pulse(?:\s+rate)?)\s*[:=\-]?\s*(\d{2,3})\s*(?:bpm|beats\s*/\s*min)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (hrMatch != null) {
    final v = double.tryParse(hrMatch.group(1)!);
    // Require explicit bpm if matched via short "hr" label to reduce false hits.
    final raw = hrMatch.group(0)!;
    final hasUnit = RegExp(r'bpm|beats', caseSensitive: false).hasMatch(raw);
    final isStrongLabel = RegExp(r'heart\s+rate|pulse', caseSensitive: false).hasMatch(raw);
    if (v != null && v >= 30 && v <= 240 && (hasUnit || isStrongLabel)) {
      results.add(ExtractedReading(
        type: 'Heart',
        label: 'Resting Heart Rate',
        value: v,
        unit: 'bpm',
        rawMatch: raw.trim(),
      ));
    }
  }

  // 2. Blood Pressure (systolic / diastolic mmHg)
  final bpSlash = RegExp(
    r'(?:blood\s+pressure|\bbp\b)\s*[:=\-]?\s*(\d{2,3})\s*/\s*(\d{2,3})\s*(?:mm\s*hg)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (bpSlash != null) {
    final sys = double.tryParse(bpSlash.group(1)!);
    final dia = double.tryParse(bpSlash.group(2)!);
    if (sys != null &&
        dia != null &&
        sys >= 50 &&
        sys <= 260 &&
        dia >= 30 &&
        dia <= 160 &&
        dia < sys) {
      results.add(ExtractedReading(
        type: 'Blood Pressure',
        label: 'Blood Pressure',
        value: sys,
        value2: dia,
        unit: 'mmHg',
        rawMatch: bpSlash.group(0)!.trim(),
      ));
    }
  } else {
    // Fallback: separate Systolic / Diastolic lines.
    final sysMatch = RegExp(
      r'systolic(?:\s+bp|\s+blood\s+pressure)?\s*[:=\-]?\s*(\d{2,3})\s*(?:mm\s*hg)?',
      caseSensitive: false,
    ).firstMatch(text);
    final diaMatch = RegExp(
      r'diastolic(?:\s+bp|\s+blood\s+pressure)?\s*[:=\-]?\s*(\d{2,3})\s*(?:mm\s*hg)?',
      caseSensitive: false,
    ).firstMatch(text);
    if (sysMatch != null && diaMatch != null) {
      final sys = double.tryParse(sysMatch.group(1)!);
      final dia = double.tryParse(diaMatch.group(1)!);
      if (sys != null &&
          dia != null &&
          sys >= 50 &&
          sys <= 260 &&
          dia >= 30 &&
          dia <= 160 &&
          dia < sys) {
        results.add(ExtractedReading(
          type: 'Blood Pressure',
          label: 'Blood Pressure',
          value: sys,
          value2: dia,
          unit: 'mmHg',
          rawMatch: '${sysMatch.group(0)!.trim()} / ${diaMatch.group(0)!.trim()}',
        ));
      }
    }
  }

  // 3. Fasting Blood Glucose / Sugar (mg/dL)
  final sugarMatch = RegExp(
    r'(?:fasting\s+(?:blood\s+)?(?:glucose|sugar)|blood\s+(?:glucose|sugar)|\bfbs\b|\bfbg\b)\s*[:=\-]?\s*(\d{2,3}(?:\.\d+)?)\s*(?:mg\s*/\s*dl)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (sugarMatch != null) {
    final v = double.tryParse(sugarMatch.group(1)!);
    if (v != null && v >= 20 && v <= 800) {
      results.add(ExtractedReading(
        type: 'Sugar',
        label: 'Fasting Blood Sugar',
        value: v,
        unit: 'mg/dL',
        rawMatch: sugarMatch.group(0)!.trim(),
      ));
    }
  }

  // 4. HbA1c (%)
  final hba1cMatch = RegExp(
    r'(?:hba1c|hb\s*a1c|a1c|glycated\s+h[ae]*moglobin)\s*[:=\-]?\s*(\d{1,2}(?:\.\d{1,2})?)\s*%',
    caseSensitive: false,
  ).firstMatch(text);
  if (hba1cMatch != null) {
    final v = double.tryParse(hba1cMatch.group(1)!);
    if (v != null && v >= 3.0 && v <= 20.0) {
      results.add(ExtractedReading(
        type: 'HbA1c',
        label: 'HbA1c',
        value: v,
        unit: '%',
        rawMatch: hba1cMatch.group(0)!.trim(),
      ));
    }
  }

  return ExtractionResult(readings: results, reportDate: reportDate);
}
