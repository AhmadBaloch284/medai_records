import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/network_errors.dart';

void main() {
  group('network_errors', () {
    test('detects offline exceptions', () {
      expect(isOfflineError(const SocketException('Failed host lookup')), isTrue);
      expect(isOfflineError(TimeoutException('timed out')), isTrue);
      expect(
        isOfflineError(Exception('ClientException: Failed host lookup')),
        isTrue,
      );
      expect(isOfflineError(Exception('Invalid password')), isFalse);
    });

    test('returns plain-English offline message', () {
      expect(
        friendlyErrorMessage(const SocketException('no network')),
        contains('No internet connection'),
      );
      expect(
        friendlyErrorMessage(Exception('other'), fallback: 'Custom fallback'),
        'Custom fallback',
      );
    });
  });
}
