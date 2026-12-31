/// Build-time settings, supplied with `--dart-define` or
/// `--dart-define-from-file=env.json`.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The publishable key. Safe to ship: row-level security guards the data.
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Where the web app is hosted; printed inside table QR codes.
  static const publicUrl = String.fromEnvironment(
    'PUBLIC_APP_URL',
    defaultValue: 'http://localhost:8080',
  );

  /// Without a backend the app runs on in-memory sample data.
  static bool get isDemo => supabaseUrl.isEmpty || supabaseKey.isEmpty;
}
