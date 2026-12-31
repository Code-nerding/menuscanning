/// The link printed in a table's QR code: `<app url>/t/<token>`.
///
/// Being a normal link, any phone camera opens it in the browser; the in-app
/// scanner reads the token straight out of it.
abstract final class TableCode {
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static String link(String baseUrl, String token) =>
      '${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/t/$token';

  /// Extracts the token from a scanned link or a bare token, or returns null
  /// when [scanned] is not one of our codes.
  static String? parse(String scanned) {
    final value = scanned.trim();
    if (_uuid.hasMatch(value)) return value.toLowerCase();
    final segments = Uri.tryParse(value)?.pathSegments ?? const [];
    final index = segments.lastIndexOf('t');
    if (index < 0 || index + 1 >= segments.length) return null;
    final token = segments[index + 1];
    return _uuid.hasMatch(token) ? token.toLowerCase() : null;
  }
}
