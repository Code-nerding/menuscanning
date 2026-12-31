/// A failure with a stable [code] the UI can translate.
///
/// Codes raised by the database (see `supabase/migrations`) are passed through
/// unchanged; the constants below cover failures detected on the client.
class AppException implements Exception {
  const AppException(this.code);

  static const network = AppException('network');
  static const unknown = AppException('unknown');
  static const notFound = AppException('not_found');

  final String code;

  @override
  String toString() => 'AppException($code)';
}
