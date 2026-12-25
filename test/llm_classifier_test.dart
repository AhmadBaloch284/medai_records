import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/pii_redactor.dart';
import 'package:medai_records/utils/report_classifier.dart';

void main() {
  group('redactPersonalIdentifiers', () {
    test('strips CNIC, phone, email, labeled patient name, and known name', () {
      const raw = '''
      City Diagnostic Lab
      Patient Name: Ali Khan
      CNIC: 35202-1234567-1
      Alt ID: 3520212345671
      Phone: +92 300 1234567
      Mobile: 03001234567
      Email: ali.khan@example.com
      Comments for Ali Khan: Fasting blood glucose 135 mg/dL, HbA1c 6.9%.
      ''';

      final cleaned = redactPersonalIdentifiers(raw, knownName: 'Ali Khan');

      expect(cleaned, isNot(contains('Ali Khan')));
      expect(cleaned, isNot(contains('35202-1234567-1')));
      expect(cleaned, isNot(contains('3520212345671')));
      expect(cleaned, isNot(contains('300 1234567')));
      expect(cleaned, isNot(contains('03001234567')));
      expect(cleaned, isNot(contains('ali.khan@example.com')));
      // Clinical text must remain intact for accurate classification.
      expect(cleaned, contains('Fasting blood glucose 135 mg/dL'));
      expect(cleaned, contains('HbA1c 6.9%'));
    });
  });

  group('parseLlmClassificationResponse', () {
    test('parses valid strict JSON string and clamps confidence', () {
      final result = parseLlmClassificationResponse(
        '{"category":"Sugar","confidence":0.92,"reason":"Report lists fasting glucose and HbA1c."}',
      );

      expect(result, isNotNull);
      expect(result!.category, 'Sugar');
      expect(result.confidence, 0.92);
      expect(result.source, 'gemini');
      expect(result.reason, 'Report lists fasting glucose and HbA1c.');
      expect(result.needsUserChoice, isFalse);
    });

    test('parses already-decoded map response from Supabase invoke()', () {
      final result = parseLlmClassificationResponse({
        'category': 'Heart',
        'confidence': 1.4, // clamped to 1.0
        'reason': 'Contains ECG findings and LDL cholesterol values.',
      });

      expect(result, isNotNull);
      expect(result!.category, 'Heart');
      expect(result.confidence, 1.0);
      expect(result.source, 'gemini');
    });

    test('rejects invalid JSON, unknown category, bad confidence, or empty reason', () {
      expect(parseLlmClassificationResponse('not json at all'), isNull);
      expect(
        parseLlmClassificationResponse(
          '{"category":"Kidney","confidence":0.9,"reason":"Wrong label."}',
        ),
        isNull,
      );
      expect(
        parseLlmClassificationResponse(
          '{"category":"Heart","confidence":"high","reason":"Not numeric."}',
        ),
        isNull,
      );
      expect(
        parseLlmClassificationResponse(
          '{"category":"Heart","confidence":0.8,"reason":"   "}',
        ),
        isNull,
      );
    });
  });

  group('classifyReportHybrid', () {
    const sampleSugarText =
        'Fasting Blood Glucose: 142 mg/dL. HbA1c: 7.2%. Diabetes follow-up.';

    test('uses Gemini result when online, enabled, and valid JSON returned', () async {
      String? sentText;
      final result = await classifyReportHybrid(
        text: 'Patient Name: Sara Ahmed\n$sampleSugarText',
        fileName: 'scan.pdf',
        patientName: 'Sara Ahmed',
        onlineEnabled: true,
        callLlm: (redacted) async {
          sentText = redacted;
          return {
            'category': 'Sugar',
            'confidence': 0.96,
            'reason': 'Mentions elevated fasting glucose and HbA1c.',
          };
        },
      );

      expect(sentText, isNotNull);
      expect(sentText, isNot(contains('Sara Ahmed')));
      expect(result.source, 'gemini');
      expect(result.category, 'Sugar');
      expect(result.confidence, 0.96);
      expect(result.reason, 'Mentions elevated fasting glucose and HbA1c.');
    });

    test('falls back silently to keywords when Gemini returns invalid JSON', () async {
      final result = await classifyReportHybrid(
        text: sampleSugarText,
        fileName: 'scan.pdf',
        onlineEnabled: true,
        callLlm: (_) async => '{broken json',
      );

      expect(result.source, 'keywords');
      expect(result.category, 'Sugar');
      expect(result.reason, isNull);
    });

    test('falls back silently to keywords when Gemini times out', () async {
      final result = await classifyReportHybrid(
        text: sampleSugarText,
        fileName: 'scan.pdf',
        onlineEnabled: true,
        timeout: const Duration(milliseconds: 50),
        callLlm: (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return {
            'category': 'Heart',
            'confidence': 0.99,
            'reason': 'Too slow to use.',
          };
        },
      );

      expect(result.source, 'keywords');
      expect(result.category, 'Sugar');
    });

    test('falls back silently to keywords on rate limit or network failure', () async {
      final result = await classifyReportHybrid(
        text: sampleSugarText,
        fileName: 'scan.pdf',
        onlineEnabled: true,
        callLlm: (_) async => throw Exception('HTTP 429 rate limit'),
      );

      expect(result.source, 'keywords');
      expect(result.category, 'Sugar');
    });

    test('never calls the network when online AI toggle is OFF', () async {
      var called = false;
      final result = await classifyReportHybrid(
        text: sampleSugarText,
        fileName: 'scan.pdf',
        onlineEnabled: false,
        callLlm: (_) async {
          called = true;
          return {
            'category': 'Heart',
            'confidence': 0.99,
            'reason': 'Should never be called.',
          };
        },
      );

      expect(called, isFalse);
      expect(result.source, 'keywords');
      expect(result.category, 'Sugar');
    });
  });
}
