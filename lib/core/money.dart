/// Money is always held in integer minor units (cents). No doubles anywhere.
enum Currency {
  usd('USD'),
  zwg('ZWG');

  const Currency(this.code);

  final String code;

  static Currency? fromCode(String code) {
    for (final currency in values) {
      if (currency.code == code.toUpperCase()) return currency;
    }
    return null;
  }
}

/// `125000` becomes `1,250.00`.
String formatMinor(int minor) {
  final digits = minor.abs().toString().padLeft(3, '0');
  final whole = digits.substring(0, digits.length - 2);
  final cents = digits.substring(digits.length - 2);
  final grouped = whole.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${minor < 0 ? '−' : ''}$grouped.$cents';
}

String formatMoney(int minor, [Currency currency = Currency.usd]) =>
    '${currency.code} ${formatMinor(minor)}';

/// Short form for lists and figures: `$25.00`. ZWG always keeps its code.
String formatFigure(int minor, [Currency currency = Currency.usd]) =>
    currency == Currency.usd
    ? '${minor < 0 ? '−' : ''}\$${formatMinor(minor.abs())}'
    : formatMoney(minor, currency);

String formatFigureOrUnknown(int? minor, [Currency currency = Currency.usd]) =>
    minor == null ? 'Unknown' : formatFigure(minor, currency);

/// Shown wherever a figure was never recorded. Never replaced with zero.
String formatMoneyOrUnknown(int? minor, [Currency currency = Currency.usd]) =>
    minor == null ? 'Unknown' : formatMoney(minor, currency);

/// Parses what a person types into a money box: `120`, `120.5`, `1,250.00`.
/// Returns null for anything else, including negatives.
int? parseMinor(String input) {
  final text = input.trim();
  if (!RegExp(
    r'^(?:\d{1,9}|\d{1,3}(?:,\d{3}){1,2})(?:\.\d{1,2})?$',
  ).hasMatch(text)) {
    return null;
  }
  final parts = text.replaceAll(',', '').split('.');
  final cents = parts.length == 1 ? '00' : parts[1].padRight(2, '0');
  return int.parse(parts[0]) * 100 + int.parse(cents);
}
