import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/models/access_token.dart';

void main() {
  group('formatRemaining', () {
    test('formats hours, minutes, and seconds with leading zeros', () {
      expect(
        formatRemaining(const Duration(hours: 1, minutes: 5, seconds: 9)),
        '01:05:09',
      );
      expect(formatRemaining(const Duration(minutes: 59, seconds: 59)), '00:59:59');
      expect(formatRemaining(const Duration(hours: 2)), '02:00:00');
    });

    test('clamps negative durations to 00:00:00', () {
      expect(formatRemaining(const Duration(seconds: -10)), '00:00:00');
      expect(formatRemaining(Duration.zero), '00:00:00');
    });
  });
}
