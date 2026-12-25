import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:medai_records/models/app_user.dart';
import 'package:medai_records/repositories/auth_repository.dart';
import 'package:medai_records/screens/login_screen.dart';
import 'package:medai_records/theme/app_theme.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository mockAuth;

  setUp(() {
    mockAuth = MockAuthRepository();
  });

  Widget buildSubject() {
    return Provider<AuthRepository>.value(
      value: mockAuth,
      child: MaterialApp(
        theme: AppTheme.light,
        home: const LoginScreen(),
        routes: {
          '/home': (_) => const Scaffold(body: Text('Home Placeholder')),
        },
      ),
    );
  }

  testWidgets('login shows validation errors when submitted empty',
      (tester) async {
    await tester.pumpWidget(buildSubject());

    final loginBtn = find.widgetWithText(ElevatedButton, 'Login');
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pump();

    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
    verifyNever(
      () => mockAuth.login(
        email: any(named: 'email'),
        password: any(named: 'password'),
        role: any(named: 'role'),
      ),
    );
  });

  testWidgets('login rejects invalid email and short password', (tester) async {
    await tester.pumpWidget(buildSubject());

    await tester.enterText(find.byType(TextFormField).at(0), 'invalid-email');
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    final loginBtn = find.widgetWithText(ElevatedButton, 'Login');
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Password must be at least 6 characters'), findsOneWidget);
  });

  testWidgets('sign-up validates patient fields and password mismatch',
      (tester) async {
    await tester.pumpWidget(buildSubject());

    // Switch to Sign Up mode.
    final signUpToggle = find.widgetWithText(TextButton, 'Sign Up');
    await tester.ensureVisible(signUpToggle);
    await tester.tap(signUpToggle);
    await tester.pumpAndSettle();

    // Submit empty sign-up form.
    final signUpBtn = find.widgetWithText(ElevatedButton, 'Sign Up');
    await tester.ensureVisible(signUpBtn);
    await tester.tap(signUpBtn);
    await tester.pump();

    expect(find.text('Please enter your name'), findsOneWidget);
    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your age'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);

    // Fill fields with mismatched confirm password.
    await tester.enterText(find.byType(TextFormField).at(0), 'Ali Khan');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'ali@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), '24');
    await tester.enterText(find.byType(TextFormField).at(3), 'secret1');
    await tester.enterText(find.byType(TextFormField).at(4), 'secret2');
    await tester.ensureVisible(signUpBtn);
    await tester.tap(signUpBtn);
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('sign-up as Doctor requires selecting a specialty',
      (tester) async {
    await tester.pumpWidget(buildSubject());

    final signUpToggle = find.widgetWithText(TextButton, 'Sign Up');
    await tester.ensureVisible(signUpToggle);
    await tester.tap(signUpToggle);
    await tester.pumpAndSettle();

    final doctorTile = find.text('Doctor');
    await tester.ensureVisible(doctorTile);
    await tester.tap(doctorTile);
    await tester.pump();

    final signUpBtn = find.widgetWithText(ElevatedButton, 'Sign Up');
    await tester.ensureVisible(signUpBtn);
    await tester.tap(signUpBtn);
    await tester.pump();

    expect(find.text('Please select your specialty'), findsOneWidget);
  });

  testWidgets('valid login calls AuthRepository and navigates home',
      (tester) async {
    when(
      () => mockAuth.login(
        email: 'patient@medicare.com',
        password: 'password123',
        role: 'Patient',
      ),
    ).thenAnswer(
      (_) async => const AppUser(
        id: '7',
        name: 'Ali Khan',
        email: 'patient@medicare.com',
        role: 'Patient',
        age: 24,
      ),
    );

    await tester.pumpWidget(buildSubject());

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Patient@MediCare.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    final loginBtn = find.widgetWithText(ElevatedButton, 'Login');
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pumpAndSettle();

    verify(
      () => mockAuth.login(
        email: 'patient@medicare.com',
        password: 'password123',
        role: 'Patient',
      ),
    ).called(1);
    expect(find.text('Home Placeholder'), findsOneWidget);
  });

  testWidgets('failed login shows error snackbar', (tester) async {
    when(
      () => mockAuth.login(
        email: 'wrong@medicare.com',
        password: 'password123',
        role: 'Patient',
      ),
    ).thenThrow(
      const AuthException('Wrong email or password. Please try again.'),
    );

    await tester.pumpWidget(buildSubject());

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'wrong@medicare.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    final loginBtn = find.widgetWithText(ElevatedButton, 'Login');
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pumpAndSettle();

    expect(
      find.text('Wrong email or password. Please try again.'),
      findsOneWidget,
    );
  });
}
