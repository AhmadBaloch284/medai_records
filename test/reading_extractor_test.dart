import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/reading_extractor.dart';

void main() {
  group('extractReadingsFromText', () {
    test('extracts heart rate, BP, fasting glucose, HbA1c, and date', () {
      const sample = '''
      MediLab Diagnostic Report
      Date: 14 Mar 2026
      Resting Heart Rate: 76 bpm
      Blood Pressure: 132/84 mmHg
      Fasting Blood Sugar: 118 mg/dL
      HbA1c: 6.4%
      ''';

      final result = extractReadingsFromText(sample);
      expect(result.reportDate, DateTime(2026, 3, 14));
      expect(result.readings.length, 4);

      final hr = result.readings.firstWhere((r) => r.type == 'Heart');
      expect(hr.value, 76);
      expect(hr.unit, 'bpm');
      expect(hr.saveableToTrends, isTrue);

      final bp = result.readings.firstWhere((r) => r.type == 'Blood Pressure');
      expect(bp.value, 132);
      expect(bp.value2, 84);
      expect(bp.unit, 'mmHg');

      final sugar = result.readings.firstWhere((r) => r.type == 'Sugar');
      expect(sugar.value, 118);
      expect(sugar.unit, 'mg/dL');

      final a1c = result.readings.firstWhere((r) => r.type == 'HbA1c');
      expect(a1c.value, 6.4);
      expect(a1c.unit, '%');
      expect(a1c.saveableToTrends, isFalse);
    });

    test('extracts blood pressure from separate systolic and diastolic lines', () {
      const sample = '''
      Report Date: 2026-02-20
      Systolic BP: 140 mmHg
      Diastolic BP: 90 mmHg
      ''';

      final result = extractReadingsFromText(sample);
      expect(result.reportDate, DateTime(2026, 2, 20));
      expect(result.readings.length, 1);
      expect(result.readings.first.value, 140);
      expect(result.readings.first.value2, 90);
    });

    test('ignores implausible values (e.g. diastolic >= systolic)', () {
      const sample = '''
      Blood Pressure: 80/120 mmHg
      Heart Rate: 999 bpm
      ''';

      final result = extractReadingsFromText(sample);
      expect(result.readings, isEmpty);
    });

    test('parses numeric DD/MM/YYYY and Month DD, YYYY dates', () {
      expect(extractReportDate('Collected: 05/04/2026'), DateTime(2026, 4, 5));
      expect(
        extractReportDate('Reported on January 9, 2026'),
        DateTime(2026, 1, 9),
      );
      expect(extractReportDate('No date here'), isNull);
    });
  });
}
