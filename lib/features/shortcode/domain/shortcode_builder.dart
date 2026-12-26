import 'shortcode_method.dart';

class ShortcodeBuildResult {
  const ShortcodeBuildResult.valid(this.code)
    : error = null,
      fallbackCode = null;
  const ShortcodeBuildResult.invalid(this.error, String fallbackCode)
    : code = fallbackCode,
      fallbackCode = fallbackCode;

  final String code;
  final String? error;
  final String? fallbackCode;

  bool get isValid => error == null;
}

class ShortcodeBuilder {
  const ShortcodeBuilder();

  /// Local safety limit for one Cash In, in whole US dollars. The agent can
  /// change it in Settings. It never overrides EcoCash's own limits.
  static const defaultCashInMaxUsd = 500;

  ShortcodeBuildResult build({
    required ShortcodeMethod method,
    required String rawTarget,
    required String rawAmount,
    String rawSender = '',
    int cashInMaxUsd = defaultCashInMaxUsd,
  }) {
    var sender = '';
    if (method.needsSenderNumber) {
      sender = _normalizeZimNumber(rawSender);
      if (!_isValidZimMsisdn(sender)) {
        return ShortcodeBuildResult.invalid(
          'Enter a sender number like 0772123456.',
          method.baseCode,
        );
      }
    }

    final target = method.needsAgentCode
        ? _sanitizeAgentCode(rawTarget)
        : _normalizeZimNumber(rawTarget);

    if (method.needsAgentCode) {
      if (!_isValidAgentCode(target)) {
        return ShortcodeBuildResult.invalid(
          'Enter an agent code with 4 to 6 digits.',
          method.baseCode,
        );
      }
    } else if (!_isValidZimMsisdn(target)) {
      return ShortcodeBuildResult.invalid(
        'Enter a number like 0772123456.',
        method.baseCode,
      );
    }

    final amount = _sanitizeIntegerAmount(rawAmount);
    if (amount == null) {
      return ShortcodeBuildResult.invalid(
        'Enter whole dollars, no cents.',
        method.baseCode,
      );
    }

    if (exceedsCashInMax(method, int.parse(amount), cashInMaxUsd)) {
      return ShortcodeBuildResult.invalid(
        'Enter USD $cashInMaxUsd or less.',
        method.baseCode,
      );
    }

    String stripped(String number) => method.stripLeadingZero
        ? number.replaceFirst(RegExp('^0'), '')
        : number;

    return ShortcodeBuildResult.valid(
      method.build(stripped(target), amount, sender: stripped(sender)),
    );
  }

  /// Only Cash In has a local limit. No other method inherits it.
  bool exceedsCashInMax(ShortcodeMethod method, int amountUsd, int maxUsd) =>
      method == ShortcodeMethod.cashIn && amountUsd > maxUsd;

  /// Returns the whole-dollar amount when valid, or null. Never rounds.
  int? validAmount(String input) {
    final amount = _sanitizeIntegerAmount(input);
    return amount == null ? null : int.parse(amount);
  }

  String normalizePhoneCandidate(String input) => _normalizeZimNumber(input);

  /// Returns the normalized phone number when valid, or null.
  String? normalizedValidPhone(String input) {
    final number = _normalizeZimNumber(input);
    return _isValidZimMsisdn(number) ? number : null;
  }

  /// Returns the normalized target when it is valid on its own
  /// (regardless of amount), or null.
  String? normalizedValidTarget({
    required ShortcodeMethod method,
    required String rawTarget,
  }) {
    if (method.needsAgentCode) {
      final code = _sanitizeAgentCode(rawTarget);
      return _isValidAgentCode(code) ? code : null;
    }
    final number = _normalizeZimNumber(rawTarget);
    return _isValidZimMsisdn(number) ? number : null;
  }

  String _normalizeZimNumber(String input) {
    var number = input.replaceAll(RegExp(r'[^0-9+]'), '');
    if (number.isEmpty) return '';
    if (number.startsWith('+263')) return '0${number.substring(4)}';
    if (number.startsWith('263')) return '0${number.substring(3)}';
    if (RegExp(r'^7\d{8}$').hasMatch(number)) return '0$number';
    return number;
  }

  String _sanitizeAgentCode(String input) {
    return input.replaceAll(RegExp(r'\D'), '');
  }

  bool _isValidZimMsisdn(String number) {
    return RegExp(r'^07[0-9]{8}$').hasMatch(number);
  }

  bool _isValidAgentCode(String code) {
    return RegExp(r'^\d{4,6}$').hasMatch(code);
  }

  String? _sanitizeIntegerAmount(String input) {
    var value = input.trim().replaceAll(RegExp(r'\s'), '');
    if (value.contains('.') || value.contains(',')) return null;
    if (!RegExp(r'^\d+$').hasMatch(value)) return null;
    final parsed = int.tryParse(value);
    if (parsed == null || parsed <= 0) return null;
    return parsed.toString();
  }
}
