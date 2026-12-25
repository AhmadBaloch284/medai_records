import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/models/reading.dart';

void main() {
  Reading r(String type, double v, {double? v2, required DateTime date}) =>
      Reading(type: type, value: v, value2: v2, date: date);

  group('Reading.display', () {
    test('formats single values without unnecessary decimals', () {
      expect(r('Heart', 72, date: DateTime(2026, 1, 1)).display, '72');
      expect(r('Sugar', 95.5, date: DateTime(2026, 1, 1)).display, '95.5');
    });

    test('formats blood pressure as systolic/diastolic', () {
      expect(
        r('Blood Pressure', 120, v2: 80, date: DateTime(2026, 1, 1)).display,
        '120/80',
      );
    });
  });

  group('analyzeReadings', () {
    test('reports Normal for in-range single reading and asks for more data', () {
      final insight = analyzeReadings(
        'Heart',
        [r('Heart', 72, date: DateTime(2026, 5, 1))],
      );
      expect(insight.status, 'Normal');
      expect(insight.color, Colors.green);
      expect(insight.message, contains('Add more readings'));
    });

    test('reports Low when below normal minimum', () {
      final insight = analyzeReadings(
        'Sugar',
        [r('Sugar', 60, date: DateTime(2026, 5, 1))],
      );
      expect(insight.status, 'Low');
      expect(insight.color, Colors.red);
      expect(insight.message, contains('discussing this with your doctor'));
    });

    test('reports Slightly high within 15% above normal max', () {
      // Sugar normalMax = 100, 115 is boundary for Slightly high.
      final insight = analyzeReadings(
        'Sugar',
        [r('Sugar', 110, date: DateTime(2026, 5, 1))],
      );
      expect(insight.status, 'Slightly high');
      expect(insight.color, Colors.orange);
    });

    test('reports High when more than 15% above normal max', () {
      final insight = analyzeReadings(
        'Sugar',
        [r('Sugar', 140, date: DateTime(2026, 5, 1))],
      );
      expect(insight.status, 'High');
      expect(insight.color, Colors.red);
    });

    test('escalates Blood Pressure status based on diastolic value', () {
      final slightlyHigh = analyzeReadings(
        'Blood Pressure',
        [r('Blood Pressure', 118, v2: 85, date: DateTime(2026, 5, 1))],
      );
      expect(slightlyHigh.status, 'Slightly high');

      final high = analyzeReadings(
        'Blood Pressure',
        [r('Blood Pressure', 118, v2: 95, date: DateTime(2026, 5, 1))],
      );
      expect(high.status, 'High');
    });

    test('calculates stable, up, and down trends across multiple readings', () {
      final stable = analyzeReadings('Heart', [
        r('Heart', 72, date: DateTime(2026, 1, 1)),
        r('Heart', 72, date: DateTime(2026, 2, 1)),
      ]);
      expect(stable.message, contains('Stable since'));

      final up = analyzeReadings('Sugar', [
        r('Sugar', 100, date: DateTime(2026, 1, 1)),
        r('Sugar', 120, date: DateTime(2026, 2, 1)),
      ]);
      expect(up.message, contains('Up 20%'));

      final down = analyzeReadings('Blood Pressure', [
        r('Blood Pressure', 140, v2: 90, date: DateTime(2026, 1, 1)),
        r('Blood Pressure', 112, v2: 75, date: DateTime(2026, 2, 1)),
      ]);
      expect(down.message, contains('Down 20%'));
    });
  });
}
