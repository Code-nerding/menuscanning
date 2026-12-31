import 'package:intl/intl.dart';

/// Formats and parses amounts held as integers in a currency's minor unit.
abstract final class Money {
  static int decimals(String currency) =>
      NumberFormat.simpleCurrency(name: currency).decimalDigits ?? 2;

  static String format(int minor, String currency, {String? locale}) {
    final digits = decimals(currency);
    // intl has no Kinyarwanda data, so fall back to its default there.
    final known = locale != null && NumberFormat.localeExists(locale);
    return NumberFormat.simpleCurrency(
      locale: known ? locale : 'en',
      name: currency,
    ).format(minor / _scale(digits));
  }

  /// A plain number suitable for editing, e.g. `12.50`.
  static String toInput(int minor, String currency) {
    final digits = decimals(currency);
    return (minor / _scale(digits)).toStringAsFixed(digits);
  }

  /// Reads user input without going through floating point. Returns null when
  /// it is not a non-negative amount the currency can represent.
  static int? parse(String input, String currency) {
    final digits = decimals(currency);
    final match = RegExp(r'^(\d{1,9})(?:[.,](\d*))?$').firstMatch(input.trim());
    if (match == null) return null;
    final fraction = match.group(2) ?? '';
    if (fraction.length > digits) return null;
    return int.parse(match.group(1)!) * _scale(digits) +
        (digits == 0 ? 0 : int.parse(fraction.padRight(digits, '0')));
  }

  static int _scale(int digits) {
    var scale = 1;
    for (var i = 0; i < digits; i++) {
      scale *= 10;
    }
    return scale;
  }
}
