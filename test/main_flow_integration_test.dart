import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:medai_records/models/access_token.dart';
import 'package:medai_records/models/app_user.dart';
import 'package:medai_records/models/doctor.dart';
import 'package:medai_records/models/reading.dart';
import 'package:medai_records/models/report.dart';
import 'package:medai_records/repositories/auth_repository.dart';
import 'package:medai_records/repositories/doctor_repository.dart';
import 'package:medai_records/repositories/reading_repository.dart';
import 'package:medai_records/repositories/report_repository.dart';
import 'package:medai_records/repositories/token_repository.dart';
import 'package:medai_records/screens/doctor_home.dart';
import 'package:medai_records/screens/login_screen.dart';
import 'package:medai_records/theme/app_theme.dart';
import 'package:medai_records/widgets/token_sheet.dart';

// ======================= In-memory fake repositories =======================

class _FakeAuthRepo implements AuthRepository {
  final Map<String, AppUser> _users = {
    'ayesha@medicare.com': const AppUser(
      id: 'doc-1',
      name: 'Dr. Ayesha Khan',
      email: 'ayesha@medicare.com',
      role: 'Doctor',
      specialty: 'Cardiologist',
    ),
  };
  AppUser? current;

  @override
  Future<AppUser?> getCurrentUser() async => current;

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required String role,
    int? age,
    String? specialty,
  }) async {
    final user = AppUser(
      id: 'pat-${_users.length + 1}',
      name: name.trim(),
      email: email.trim().toLowerCase(),
      role: role,
      age: age,
      specialty: specialty,
    );
    _users[user.email] = user;
    current = user;
    return user;
  }

  @override
  Future<AppUser> login({
    required String email,
    required String password,
    required String role,
  }) async {
    final u = _users[email.trim().toLowerCase()];
    if (u == null || u.role != role) {
      throw const AuthException('Invalid credentials');
    }
    current = u;
    return u;
  }

  @override
  Future<AppUser?> getUserById(String id) async =>
      _users.values.where((u) => u.id == id).firstOrNull;

  @override
  Future<void> updateProfile({
    required String id,
    required String name,
    int? age,
    String? specialty,
  }) async {}

  @override
  Future<bool> changePassword({
    required String id,
    required String currentPassword,
    required String newPassword,
  }) async =>
      true;

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> deleteAccount() async {
    current = null;
  }

  @override
  Future<void> logout() async {
    current = null;
  }
}

class _FakeReportRepo implements ReportRepository {
  final Map<String, List<Report>> _byUser = {};

  @override
  Future<List<Report>> getReports(String userId) async =>
      List.unmodifiable(_byUser[userId] ?? const []);

  @override
  Future<String> addReport({
    required String userId,
    required String title,
    required String category,
    required String filePath,
  }) async {
    final id = 'rep-${(_byUser[userId]?.length ?? 0) + 1}';
    _byUser.putIfAbsent(userId, () => []).add(
          Report(
            id: id,
            title: title,
            category: category,
            date: DateTime(2026, 3, 14),
            filePath: filePath,
          ),
        );
    return id;
  }

  @override
  Future<String?> getLocalFilePath(Report report) async => report.filePath;

  @override
  Future<void> deleteReport(Report report) async {
    for (final list in _byUser.values) {
      list.removeWhere((r) => r.id == report.id);
    }
  }
}

class _FakeReadingRepo implements ReadingRepository {
  @override
  Future<List<Reading>> getReadings(String userId, String type) async => [];

  @override
  Future<String> addReading({
    required String userId,
    required String type,
    required double value,
    double? value2,
    required DateTime date,
  }) async =>
      'read-1';

  @override
  Future<void> deleteReading(String id) async {}

  @override
  Future<void> addSampleReadings(String userId, String type) async {}
}

class _FakeDoctorRepo implements DoctorRepository {
  @override
  Future<List<Doctor>> getDoctors() async => const [
        Doctor(
          id: 'doc-1',
          name: 'Dr. Ayesha Khan',
          specialty: 'Cardiologist',
          email: 'ayesha@medicare.com',
        ),
      ];
}

class _FakeTokenRepo implements TokenRepository {
  AccessToken? _active;
  bool _revoked = false;
  String? _patientName;

  void setPatientName(String name) => _patientName = name;

  @override
  Future<AccessToken> createToken({
    required String patientId,
    required String doctorId,
    required int hours,
  }) async {
    _revoked = false;
    _active = AccessToken(
      id: 'tok-1',
      token: 'ABC234',
      patientId: patientId,
      doctorId: doctorId,
      expiresAt: DateTime.now().add(Duration(hours: hours)),
      remainingSeconds: hours * 3600,
    );
    return _active!;
  }

  @override
  Future<AccessToken?> getActiveToken(String patientId, String doctorId) async {
    if (_revoked || _active == null) return null;
    if (_active!.patientId != patientId || _active!.doctorId != doctorId) {
      return null;
    }
    return AccessToken(
      id: _active!.id,
      token: null, // hashed on server
      patientId: _active!.patientId,
      doctorId: _active!.doctorId,
      expiresAt: _active!.expiresAt,
      remainingSeconds: _active!.remainingSeconds,
    );
  }

  @override
  Future<void> revokeToken(String id) async {
    _revoked = true;
  }

  @override
  Future<TokenRedeemResult> redeemToken({
    required String token,
    required String doctorId,
  }) async {
    final a = _active;
    if (a == null ||
        _revoked ||
        a.doctorId != doctorId ||
        a.token != token.trim().toUpperCase()) {
      return const TokenRedeemResult.failure('Invalid or expired token.');
    }
    return TokenRedeemResult.success(
      TokenGrant(
        tokenId: a.id,
        patientId: a.patientId,
        patientName: _patientName ?? 'Patient',
        expiresAt: a.expiresAt,
        remainingSeconds: a.remainingSeconds ?? 3600,
      ),
    );
  }

  @override
  Future<TokenStatus> checkTokenStatus(String tokenId) async {
    final active = _active != null && _active!.id == tokenId && !_revoked;
    return TokenStatus(
      active: active,
      remainingSeconds: active ? 3595 : 0,
    );
  }
}

void main() {
  testWidgets(
    'main flow: sign up -> upload report -> share token -> doctor views -> revoke',
    (tester) async {
      final auth = _FakeAuthRepo();
      final reports = _FakeReportRepo();
      final readings = _FakeReadingRepo();
      final doctors = _FakeDoctorRepo();
      final tokens = _FakeTokenRepo();

      Widget wrap(Widget child, String stepKey) => MultiProvider(
            key: ValueKey(stepKey),
            providers: [
              Provider<AuthRepository>.value(value: auth),
              Provider<ReportRepository>.value(value: reports),
              Provider<ReadingRepository>.value(value: readings),
              Provider<DoctorRepository>.value(value: doctors),
              Provider<TokenRepository>.value(value: tokens),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: child,
              routes: {
                '/home': (_) => const Scaffold(body: Text('Signed Up Home')),
              },
            ),
          );

      // 1. Patient signs up via LoginScreen.
      await tester.pumpWidget(wrap(const LoginScreen(), 'signup'));
      final signUpToggle = find.widgetWithText(TextButton, 'Sign Up');
      await tester.ensureVisible(signUpToggle);
      await tester.tap(signUpToggle);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Ali Khan');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'ali@medicare.com',
      );
      await tester.enterText(find.byType(TextFormField).at(2), '26');
      await tester.enterText(find.byType(TextFormField).at(3), 'password123');
      await tester.enterText(find.byType(TextFormField).at(4), 'password123');
      final signUpBtn = find.widgetWithText(ElevatedButton, 'Sign Up');
      await tester.ensureVisible(signUpBtn);
      await tester.tap(signUpBtn);
      await tester.pumpAndSettle();

      expect(find.text('Signed Up Home'), findsOneWidget);
      final patient = auth.current!;
      tokens.setPatientName(patient.name);

      // 2. Patient uploads a report (saved via ReportRepository).
      await reports.addReport(
        userId: patient.id,
        title: 'Heart ECG Summary',
        category: 'Heart',
        filePath: '/fake/heart_ecg.pdf',
      );

      // 3. Patient generates a 1-hour share token for Dr. Ayesha Khan.
      final docList = await doctors.getDoctors();
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: TokenSheet(
              patientId: patient.id,
              initial: docList.first,
              doctors: docList,
            ),
          ),
          'token_sheet',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Generate Access Token'));
      await tester.pumpAndSettle();
      expect(find.text('ABC234'), findsOneWidget);

      // 4. Doctor logs in and enters the shared token.
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: DoctorHome(
              name: docList.first.name,
              doctorId: docList.first.id,
              onLogout: () {},
            ),
          ),
          'doctor_home',
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ABC234');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Access Records'));
      await tester.pumpAndSettle();

      // Doctor sees the patient's report and live read-only header.
      expect(find.text('Ali Khan'), findsOneWidget);
      expect(find.text('Heart ECG Summary'), findsOneWidget);
      expect(find.textContaining('Read-only access'), findsOneWidget);

      // 5. Patient revokes the token; within 5 seconds the doctor view closes.
      await tokens.revokeToken('tok-1');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text('Heart ECG Summary'), findsNothing);
      expect(find.text('The patient ended your access.'), findsOneWidget);
    },
  );
}
