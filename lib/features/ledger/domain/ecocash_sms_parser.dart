import '../../../core/message_privacy.dart';
import '../../../core/money.dart';
import 'ledger_entry.dart';

enum SmsVerdict {
  /// Every field of a known format was read.
  recognised,

  /// A known format with parts missing. It can only be saved for review.
  incomplete,

  /// Not a format Shortcode knows. Nothing is read from it.
  unknown,

  /// Mentions a PIN or one-time code. Nothing is read from it.
  secret,
}

/// The fields of one EcoCash message. The message text is never kept.
class EcoCashSms {
  const EcoCashSms({
    required this.verdict,
    this.kind = EntryKind.unknown,
    this.currency,
    this.amountMinor,
    this.name,
    this.agentCode,
    this.senderPhone,
    this.reference,
    this.commissionMinor,
    this.walletBalanceMinor,
    this.commissionBalanceMinor,
  });

  final SmsVerdict verdict;
  final EntryKind kind;
  final Currency? currency;
  final int? amountMinor;
  final String? name;
  final String? agentCode;
  final String? senderPhone;
  String? get number => senderPhone ?? agentCode;
  final String? reference;
  final int? commissionMinor;
  final int? walletBalanceMinor;
  final int? commissionBalanceMinor;

  bool get isRecognised => verdict == SmsVerdict.recognised;

  /// The same facts, whatever else differs.
  bool hasSameFacts(LedgerEntry entry) =>
      entry.amountMinor == amountMinor &&
      entry.name == name &&
      (number == null || entry.number == number) &&
      entry.currency == (currency ?? Currency.usd) &&
      entry.commissionMinor == commissionMinor &&
      entry.walletBalanceMinor == walletBalanceMinor &&
      entry.commissionBalanceMinor == commissionBalanceMinor;
}

/// Match each known confirmation end to end. A balance increase alone
/// cannot distinguish a customer Cash Out from incoming agent float.
class EcoCashSmsParser {
  const EcoCashSmsParser();

  static const maxLength = 1000;

  // Limit whole dollars to nine digits, as for manually entered amounts.
  static const _money =
      r'(USD|ZWG) ?(\d{1,3}(?:[ ,]\d{3}){1,2}\.\d{2}|\d{1,9}\.\d{2})';
  static const _reference = r'([A-Z0-9]+(?:[.\-][A-Z0-9]+)*)';

  static RegExp _re(String source) => RegExp(source, caseSensitive: false);

  static final _cashIn = _re(
    '^$_money Cash-? ?In sent to (.{1,60}?)\\. ?COMM: ?$_money\\. ?'
    'TXN ID: ?$_reference\\. ?New balance: ?$_money\\.?\$',
  );
  static final _cashOut = _re(
    '^(?:EcoCash:? )?Cash[ -]?Out Confirmation: ?$_money transferred from '
    r'(?:\+?263|0)?(7\d{8}) ?[-–—] ?([^\d]{1,60}?) was successful\. ?'
    'Txn ID: ?$_reference\\. ?New wallet balance: ?$_money\\.?\$',
  );
  static final _transfer = _re(
    '^(?:EcoCash: ?)?Transfer Confirmation\\. ?$_money from '
    '(\\d{4,6}) ?- ?(.{1,60}?)\\. ?Approval Code: ?$_reference\\. ?'
    'New Wallet Balance: ?$_money\\.?\$',
  );
  static final _commissionBalance = _re(
    '^Commission Balance:? ?$_money and Txn ID:? ?$_reference\\.?\$',
  );

  static final _cashInStart = _re('^$_money Cash-? ?In sent to\\b');
  static final _transferStart = _re(
    '^(?:EcoCash: ?)?Transfer Confirmation\\. ?$_money',
  );
  static final _commissionStart = _re('^Commission Balance\\b');
  static final _anyReference = _re(
    '(?:TXN ID|Approval Code):? ?([A-Z0-9]+(?:[.\\-][A-Z0-9]+)+)',
  );

  EcoCashSms parse(String raw) {
    if (raw.trim().isEmpty || raw.length > maxLength) {
      return const EcoCashSms(verdict: SmsVerdict.unknown);
    }
    final text = raw
        .replaceAll(
          RegExp('[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]'),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (secretLabel.hasMatch(text)) {
      return const EcoCashSms(verdict: SmsVerdict.secret);
    }
    final cashIn = _cashIn.firstMatch(text);
    if (cashIn != null) {
      return _checked(
        EntryKind.cashIn,
        currencies: [cashIn[1]!, cashIn[4]!, cashIn[7]!],
        amount: cashIn[2]!,
        name: cashIn[3]!,
        commission: cashIn[5],
        reference: cashIn[6]!,
        balance: cashIn[8],
      );
    }
    final cashOut = _cashOut.firstMatch(text);
    if (cashOut != null) {
      return _checked(
        EntryKind.cashOut,
        currencies: [cashOut[1]!, cashOut[6]!],
        amount: cashOut[2]!,
        senderPhone: '0${cashOut[3]}',
        name: cashOut[4]!,
        reference: cashOut[5]!,
        balance: cashOut[7],
      );
    }
    final transfer = _transfer.firstMatch(text);
    if (transfer != null) {
      return _checked(
        EntryKind.floatFunding,
        currencies: [transfer[1]!, transfer[6]!],
        amount: transfer[2]!,
        agentCode: transfer[3],
        name: transfer[4]!,
        reference: transfer[5]!,
        balance: transfer[7],
      );
    }
    final commission = _commissionBalance.firstMatch(text);
    if (commission != null) {
      return EcoCashSms(
        verdict: SmsVerdict.recognised,
        kind: EntryKind.commissionBalance,
        currency: Currency.fromCode(commission[1]!),
        commissionBalanceMinor: _minor(commission[2]!),
        reference: commission[3]!.toUpperCase(),
      );
    }

    return _incomplete(text);
  }

  EcoCashSms _checked(
    EntryKind kind, {
    required List<String> currencies,
    required String amount,
    required String reference,
    required String name,
    String? agentCode,
    String? senderPhone,
    String? commission,
    String? balance,
  }) {
    // The full name can appear on a shared proof. Never treat a number
    // embedded in the name as part of a person's name.
    if (RegExp(r'\d').hasMatch(name) ||
        RegExp(
          r'^(?:0|263)?7\d{8}$',
        ).hasMatch(reference.replaceAll(RegExp(r'[.\-]'), ''))) {
      return const EcoCashSms(verdict: SmsVerdict.unknown);
    }
    final currency = Currency.fromCode(currencies.first);
    final amountMinor = _minor(amount);
    // Two currencies in one message, or a zero payment, is not a confirmation.
    final consistent = currencies.every(
      (c) => Currency.fromCode(c) == currency,
    );
    final hasDigit = RegExp(r'\d').hasMatch(reference);
    final isGood = consistent && amountMinor > 0 && hasDigit;
    return EcoCashSms(
      verdict: isGood ? SmsVerdict.recognised : SmsVerdict.incomplete,
      kind: kind,
      currency: currency,
      amountMinor: amountMinor,
      name: _tidyName(name),
      agentCode: agentCode,
      senderPhone: senderPhone,
      reference: hasDigit ? reference.toUpperCase() : null,
      commissionMinor: consistent && commission != null
          ? _minor(commission)
          : null,
      walletBalanceMinor: consistent && balance != null
          ? _minor(balance)
          : null,
    );
  }

  EcoCashSms _incomplete(String text) {
    final cashIn = _cashInStart.firstMatch(text);
    final transfer = _transferStart.firstMatch(text);
    final start = cashIn ?? transfer;
    if (start == null) {
      return EcoCashSms(
        verdict: _commissionStart.hasMatch(text)
            ? SmsVerdict.incomplete
            : SmsVerdict.unknown,
        kind: _commissionStart.hasMatch(text)
            ? EntryKind.commissionBalance
            : EntryKind.unknown,
      );
    }
    return EcoCashSms(
      verdict: SmsVerdict.incomplete,
      kind: cashIn != null ? EntryKind.cashIn : EntryKind.floatFunding,
      currency: Currency.fromCode(start[1]!),
      amountMinor: _minor(start[2]!),
      reference: _anyReference.firstMatch(text)?[1]?.toUpperCase(),
    );
  }

  static int _minor(String number) =>
      int.parse(number.replaceAll(RegExp(r'[ ,.]'), ''));

  static String _tidyName(String name) => name
      .trim()
      .split(' ')
      .where((word) => word.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}
