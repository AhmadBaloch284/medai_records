import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/report_classifier.dart';

void main() {
  group('classifyReportText (weighted text scoring)', () {
    test('classifies Heart reports from real clinical terms with high confidence',
        () {
      final result = classifyReportText(
        text: '''
        Patient Cardiology Report
        ECG Interpretation: Normal sinus rhythm.
        Lipid Profile: Total Cholesterol 210 mg/dL, LDL Cholesterol 135 mg/dL.
        Echocardiogram ejection fraction: 58%.
        ''',
        fileName: 'scan_001.pdf',
      );
      expect(result.category, 'Heart');
      expect(result.confidence, greaterThanOrEqualTo(0.8));
      expect(result.needsUserChoice, isFalse);
      expect(result.matchedTerms, contains('echocardiogram'));
    });

    test('classifies Blood Pressure reports from systolic/diastolic text', () {
      final result = classifyReportText(
        text: '''
        Ambulatory BP Monitoring Summary
        Average Blood Pressure: 138/88 mmHg
        Systolic blood pressure elevated; mild hypertension stage 1.
        ''',
        fileName: 'document.pdf',
      );
      expect(result.category, 'Blood Pressure');
      expect(result.confidence, greaterThanOrEqualTo(0.8));
      expect(result.needsUserChoice, isFalse);
    });

    test('PDF text overrides a misleading filename', () {
      final result = classifyReportText(
        text: '''
        Diabetes Screening Lab
        Fasting Blood Glucose: 142 mg/dL
        HbA1c: 7.2%
        Insulin resistance suspected.
        ''',
        fileName: 'heart_ecg_report.pdf',
      );
      expect(result.category, 'Sugar');
      expect(result.needsUserChoice, isFalse);
    });

    test('caps confidence low when only the filename matches (no PDF text)', () {
      final result = classifyReportText(
        text: '',
        fileName: 'heart_report.pdf',
      );
      expect(result.category, 'Heart');
      expect(result.confidence, lessThan(0.55));
      expect(result.needsUserChoice, isTrue);
    });

    test('asks user to choose when text has no medical keywords', () {
      final result = classifyReportText(
        text: 'Invoice #12345. Thank you for visiting the clinic.',
        fileName: 'receipt.pdf',
      );
      expect(result.category, isNull);
      expect(result.confidence, 0.0);
      expect(result.needsUserChoice, isTrue);
    });

    test('marks tied categories as low confidence', () {
      final result = classifyReportText(
        text: 'Troponin level normal. HbA1c test ordered.',
      );
      expect(result.confidence, lessThan(0.55));
      expect(result.needsUserChoice, isTrue);
    });
  });

  group('classifyByFileName (legacy fallback)', () {
    test('classifies heart-related filenames as Heart', () {
      expect(classifyByFileName('ECG_Report_2026.pdf'), 'Heart');
      expect(classifyByFileName('lipid_panel.pdf'), 'Heart');
    });

    test('classifies blood pressure filenames as Blood Pressure', () {
      expect(classifyByFileName('bp march.pdf'), 'Blood Pressure');
      expect(classifyByFileName('BP report.pdf'), 'Blood Pressure');
      expect(classifyByFileName('hypertension_followup.pdf'), 'Blood Pressure');
    });

    test('classifies sugar filenames as Sugar', () {
      expect(classifyByFileName('fasting_glucose.pdf'), 'Sugar');
      expect(classifyByFileName('HbA1c_2026.pdf'), 'Sugar');
    });

    test('cycles through categories for unknown filenames', () {
      expect(classifyByFileName('scan.pdf', fallbackIndex: 0), 'Heart');
      expect(classifyByFileName('scan.pdf', fallbackIndex: 1), 'Blood Pressure');
      expect(classifyByFileName('scan.pdf', fallbackIndex: 2), 'Sugar');
    });
  });
}
