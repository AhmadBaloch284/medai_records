import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/app_config.dart';
import 'repositories/auth_repository.dart';
import 'repositories/doctor_repository.dart';
import 'repositories/reading_repository.dart';
import 'repositories/report_repository.dart';
import 'repositories/supabase/supabase_auth_repository.dart';
import 'repositories/supabase/supabase_doctor_repository.dart';
import 'repositories/supabase/supabase_reading_repository.dart';
import 'repositories/supabase/supabase_report_repository.dart';
import 'repositories/supabase/supabase_token_repository.dart';
import 'repositories/token_repository.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';
import 'utils/encrypted_file_cache.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Delete any leftover temporary decrypted PDF files from previous runs.
  await EncryptedFileCache.instance.clearTempViews();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  runApp(const MedAIApp());
}

class MedAIApp extends StatelessWidget {
  final AuthRepository? authRepository;
  final ReportRepository? reportRepository;
  final ReadingRepository? readingRepository;
  final TokenRepository? tokenRepository;
  final DoctorRepository? doctorRepository;

  const MedAIApp({
    super.key,
    this.authRepository,
    this.reportRepository,
    this.readingRepository,
    this.tokenRepository,
    this.doctorRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthRepository>(
          create: (_) => authRepository ?? SupabaseAuthRepository(),
        ),
        Provider<ReportRepository>(
          create: (_) => reportRepository ?? SupabaseReportRepository(),
        ),
        Provider<ReadingRepository>(
          create: (_) => readingRepository ?? SupabaseReadingRepository(),
        ),
        Provider<TokenRepository>(
          create: (_) => tokenRepository ?? SupabaseTokenRepository(),
        ),
        Provider<DoctorRepository>(
          create: (_) => doctorRepository ?? SupabaseDoctorRepository(),
        ),
      ],
      child: MaterialApp(
        title: 'MedAI Records',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: '/',
        routes: {
          '/': (context) => const SplashScreen(),
          '/login': (context) => const LoginScreen(),
          '/home': (context) => const HomeScreen(),
        },
      ),
    );
  }
}
