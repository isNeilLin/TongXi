class Env {
  const Env._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Local Supabase dev stack — used to unlock shortcuts that must not ship:
  /// any phone number on the login screen is rewritten to a single test
  /// account that is in `[auth.sms.test_otp]`, so the OTP is always 123456.
  static bool get isLocalDev =>
      supabaseUrl.contains('127.0.0.1') ||
      supabaseUrl.contains('localhost') ||
      supabaseUrl.contains('10.0.2.2'); // Android emulator host alias

  /// The whitelisted phone for local dev (must match `[auth.sms.test_otp]`).
  static const String localDevPhone = '+8613812345678';
  static const String localDevOtp = '123456';
}

