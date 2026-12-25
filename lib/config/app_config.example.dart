/// Template for your local Supabase configuration.
///
/// Setup:
///   1. Copy this file to `lib/config/app_config.dart` (already git-ignored).
///   2. Fill in your Supabase Project URL and Publishable/anon key.
///   3. NEVER put your `service_role` key in the Flutter app!
///   4. Never commit `lib/config/app_config.dart` to Git.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = 'https://YOUR-PROJECT-ID.supabase.co';
  static const String supabaseAnonKey = 'YOUR-PUBLISHABLE-OR-ANON-KEY';
  static const String reportsBucket = 'reports';
}
