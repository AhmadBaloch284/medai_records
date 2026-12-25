import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:medai_records/models/access_token.dart';
import 'package:medai_records/models/reading.dart';
import 'package:medai_records/models/report.dart';
import 'package:medai_records/repositories/reading_repository.dart';
import 'package:medai_records/repositories/report_repository.dart';
import 'package:medai_records/repositories/token_repository.dart';
import 'package:medai_records/screens/doctor_home.dart';
import 'package:medai_records/theme/app_theme.dart';

class MockTokenRepository extends Mock implements TokenRepository {}

class MockReportRepository extends Mock implements ReportRepository {}

class MockReadingRepository extends Mock implements ReadingRepository {}

void main() {
  late MockTokenRepository mockTokens;
  late MockReportRepository mockReports;
  late MockReadingRepository mockReadings;

  setUp(() {
    mockTokens = MockTokenRepository();
    mockReports = MockReportRepository();
    mockReadings = MockReadingRepository();
  });

  Widget buildSubject() {
    return MultiProvider(
      providers: [
        Provider<TokenRepository>.value(value: mockTokens),
        Provider<ReportRepository>.value(value: mockReports),
        Provider<ReadingRepository>.value(value: mockReadings),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DoctorHome(
            name: 'Ayesha Khan',
            doctorId: 'doc-1',
            onLogout: () {},
          ),
        ),
      ),
    );
  }

  testWidgets('rejects tokens shorter than 6 characters', (tester) async {
    await tester.pumpWidget(buildSubject());

    await tester.enterText(find.byType(TextField), 'ABC');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Access Records'));
    await tester.pump();

    expect(find.text('Please enter the 6-character token.'), findsOneWidget);
    verifyNever(
      () => mockTokens.redeemToken(
        token: any(named: 'token'),
        doctorId: any(named: 'doctorId'),
      ),
    );
  });

  testWidgets('shows server error message on invalid or locked token',
      (tester) async {
    when(
      () => mockTokens.redeemToken(token: 'BAD999', doctorId: 'doc-1'),
    ).thenAnswer(
      (_) async => const TokenRedeemResult.failure(
        'Invalid or expired token. 4 attempt(s) left before lock.',
      ),
    );

    await tester.pumpWidget(buildSubject());
    await tester.enterText(find.byType(TextField), 'BAD999');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Access Records'));
    await tester.pumpAndSettle();

    expect(
      find.text('Invalid or expired token. 4 attempt(s) left before lock.'),
      findsOneWidget,
    );
  });

  testWidgets('valid token opens read-only patient records screen with server countdown',
      (tester) async {
    when(
      () => mockTokens.redeemToken(token: 'GOOD23', doctorId: 'doc-1'),
    ).thenAnswer(
      (_) async => TokenRedeemResult.success(
        TokenGrant(
          tokenId: 'tok-1',
          patientId: 'pat-1',
          patientName: 'Ali Khan',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
          remainingSeconds: 3600,
        ),
      ),
    );
    when(() => mockReports.getReports('pat-1')).thenAnswer(
      (_) async => [
        Report(
          id: 'rep-1',
          title: 'ECG Report',
          category: 'Heart',
          date: DateTime(2026, 3, 14),
        ),
      ],
    );
    when(() => mockReadings.getReadings('pat-1', any()))
        .thenAnswer((_) async => <Reading>[]);

    await tester.pumpWidget(buildSubject());
    await tester.enterText(find.byType(TextField), 'GOOD23');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Access Records'));
    await tester.pumpAndSettle();

    expect(find.text('Ali Khan'), findsOneWidget);
    expect(find.text('ECG Report'), findsOneWidget);
    expect(
      find.textContaining('Read-only access  •  expires in 01:00:00'),
      findsOneWidget,
    );
  });
}
