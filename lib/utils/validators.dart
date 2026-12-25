/// Pure validation helpers shared across login, sign-up, and profile forms.
///
/// Keeping these outside widgets makes them easy to unit test and reuse.
class Validators {
  Validators._();

  static String? name(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your name';
    }
    if (value.trim().length < 3) {
      return 'Name must be at least 3 characters';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email';
    }
    final ok = RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$').hasMatch(value.trim());
    return ok ? null : 'Enter a valid email address';
  }

  static String? age(String? value) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null) return 'Please enter your age';
    if (parsed < 1 || parsed > 120) return 'Enter a valid age (1-120)';
    return null;
  }

  static String? specialty(String? value) =>
      value == null ? 'Please select your specialty' : null;

  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }

  static String? confirmPassword(String? value, String original) =>
      value != original ? 'Passwords do not match' : null;

  static String? token(String? value) =>
      (value ?? '').trim().length == 6
          ? null
          : 'Please enter the 6-character token.';
}
