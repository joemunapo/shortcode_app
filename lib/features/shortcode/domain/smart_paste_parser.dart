import 'shortcode_builder.dart';
import 'shortcode_method.dart';

enum PasteRole { sender, recipient }

enum PasteIssue {
  tooLong,
  nonUsdAmount,
  fractionalAmount,
  unclearAmount,
  malformedNumber,
  agentCodeLength,
  cashOut,
}

class PhoneCandidate {
  const PhoneCandidate(this.value, {this.role});

  /// Normalized by [ShortcodeBuilder], for example `0770000000`.
  final String value;

  /// Set only when the text labels the number clearly.
  final PasteRole? role;

  /// Econet numbers start with 077 or 078. EcoCash also has wallets on other
  /// networks, so those are questioned rather than refused.
  bool get isEconet => value.startsWith('077') || value.startsWith('078');
}

/// Everything found in the pasted text. It does not keep the text itself.
class PasteReading {
  const PasteReading({
    this.phones = const [],
    this.agentCodes = const [],
    this.amounts = const [],
    this.issues = const {},
    this.intents = const {},
    this.looksLikeConfirmation = false,
  });

  final List<PhoneCandidate> phones;
  final List<String> agentCodes;

  /// Distinct whole US dollar amounts, in the order they appear.
  final List<int> amounts;
  final Set<PasteIssue> issues;

  /// Transaction types the text names.
  final Set<ShortcodeMethod> intents;

  /// The text is an EcoCash confirmation, so the payment already happened.
  final bool looksLikeConfirmation;
}

/// Reads a recipient and an amount out of pasted text, offline and with fixed
/// rules. Each rule claims the characters it understands so that later rules
/// cannot reuse them: a phone number can never turn into an amount.
class SmartPasteParser {
  const SmartPasteParser([this._builder = const ShortcodeBuilder()]);

  static const maxLength = 1000;

  /// Marks for claimed text. [_who] stands for a phone number or agent code.
  static const _used = '\u0001';
  static const _who = '\u0002';

  final ShortcodeBuilder _builder;

  static RegExp _re(String source) => RegExp(source, caseSensitive: false);

  static final _invisible = RegExp(
    '[\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF\u0000-\u0008]',
  );
  static final _spaces = RegExp(
    '[\t\u00A0\u1680\u2000-\u200A\u202F\u205F\u3000]',
  );
  static final _dashes = RegExp('[\u2010-\u2015\u2212]');

  static final _secret = _re(
    r'\b(?:pin|otp|passcode|password|cvv|one[ \-]?time|verification\s+code)\b',
  );
  static final _labelledReference = _re(
    r'\b(?:(?:txn|transaction|trans)(?:\s*(?:id|no|ref|reference|number))?|'
    r'ref(?:erence)?(?:\s*(?:id|no|number|code))?|'
    r'(?:approval|confirmation|auth(?:orisation|orization)?)\s*(?:code|no|id)?|'
    r'(?:national\s+)?id(?:\s*(?:no|number))?|receipt(?:\s*(?:no|number))?|'
    r'invoice(?:\s*(?:no|number))?)\s*[:#.=\-]*\s*'
    r'(?=[a-z0-9.\-/]*\d)[a-z0-9]+(?:[.\-/][a-z0-9]+)*',
  );

  /// `CI-DEMO-0001`, `MP261226.1337.H00001`: capitals and digits, joined.
  static final _bareReference = RegExp(
    r'(?<![A-Za-z0-9])(?!(?:USD|US|ZWG|ZWL|ZIG|TO|FROM)[.\-])'
    r'(?=[A-Z0-9.\-]*[A-Z])(?=[A-Z0-9.\-]*\d)'
    r'[A-Z0-9]+(?:[.\-][A-Z0-9]+)+(?![A-Za-z0-9])',
  );

  /// Local, 263 and +263 numbers in the groupings people type.
  static final _phone = RegExp(
    r'(?<![A-Za-z0-9+$*])(?:'
    r'\+? ?263[ \-]?(?:7\d{8}|7\d[ \-]\d{3}[ \-]?\d{4}|7\d{2}[ \-]\d{3}[ \-]?\d{3}|7\d[ \-]\d{7})|'
    r'07\d{8}|07\d{2}[ \-]\d{3}[ \-]?\d{3}|07\d[ \-]\d{3}[ \-]?\d{4}|07\d[ \-]\d{7}|'
    r'7\d{8}|7\d{2}[ \-]\d{3}[ \-]\d{3}|7\d[ \-]\d{3}[ \-]\d{4}'
    r')(?![A-Za-z0-9*#])',
  );
  static final _phoneLike = RegExp(
    r'(?<![A-Za-z0-9$.,])(?:\+\d|263|0)[\d \-.()]*\d',
  );

  static const _month =
      r'(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
      r'aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';
  static final _dateOrTime = _re(
    r'(?<![\w$.,/\-])(?:'
    r'\d{4}[/.\-]\d{1,2}[/.\-]\d{1,2}|'
    r'\d{1,2}[/.\-]\d{1,2}[/.\-](?:\d{4}|\d{2})|'
    r'\d{1,2}/\d{1,2}|'
    r'\d{1,2}(?:st|nd|rd|th)?[ \-]+(?:of +)?'
    '$_month'
    r'\b\.?(?:,?[ \-]+\d{4})?|'
    '$_month'
    r'\.? +\d{1,2}(?:st|nd|rd|th)?(?:,? +\d{4})?|'
    r'\d{1,2}:\d{2}(?::\d{2})?(?: ?[ap]\.?m\b)?|'
    r'\d{1,2}h\d{2}|'
    r'\d{1,2} ?[ap]\.?m\b'
    r')(?![\w/]|[.:\-]\d)',
  );

  static const _usd = r'(?:USD ?\$|USD|US ?\$|\$)';
  static const _usdAfter = r'(?:USD|US ?\$|\$|(?:US ?)?dollars?|bucks?)';
  static const _otherBefore =
      r'(?:ZWG|ZWL|ZWD|ZIG|ZW ?\$|RTGS ?\$?|bond|ZAR|rands?|GBP|EUR|BWP|pula|'
      r'ZMW|MZN|[A-Z]{1,2}\$|R(?= ?\d)|£|€)';
  static const _otherAfter =
      r'(?:ZWG|ZWL|ZWD|ZIG|ZW ?\$|RTGS|bond|ZAR|rands?|GBP|pounds?|EUR|euros?|'
      r'BWP|pula|ZMW|kwacha|MZN|£|€)';
  static const _number = r'\d+(?:,\d{3})*(?:[.,]\d+)?';
  static const _numberEnd = r'(?![A-Za-z\d]|[.,]\d)';
  static final _money = _re(
    '(?<![A-Za-z\$£€])(?:(?<usd>$_usd)|(?<other>$_otherBefore))'
    ' ?[:=]? *(?<before>$_number)$_numberEnd'
    '|(?<![\\w.,])(?<after>$_number) ?'
    '(?:(?<usd2>$_usdAfter)|(?<other2>$_otherAfter))(?![A-Za-z]| ?[:=]? *\\d)',
  );
  static final _currencyLeftover = _re('(?<![A-Za-z])$_usd *\\d');
  static final _otherFollows = _re('^ *$_otherAfter(?![A-Za-z])');
  static final _continues = _re(
    r'^(?: +\d| *(?:-|/|\+|x|×|\*|or|to|and) *(?:USD|US ?\$|\$)? *\d)',
  );

  /// Commission, fees and balances are money, but never the amount to send.
  static const _notSent =
      r'(?:comm(?:ission)?|fees?|charges?|charged|tax|balance|bal|cost)';
  static final _notSentBefore = _re(
    '\\b$_notSent\\b\\.?(?: +(?:balance|is|of|was|now|after|left))*'
    ' *[:=\\-]? *(?:(?:$_usd|$_otherBefore) *)?$_number$_numberEnd',
  );
  static final _notSentAfter = _re(
    '(?<![\\w.,])(?:(?:$_usd|$_otherBefore) *)?$_number'
    ' *(?:(?:$_usdAfter|$_otherAfter) *)?$_notSent\\b'
    '(?! *(?:is|of|was|:|=)| *(?:$_usd|$_otherBefore)? *\\d)',
  );

  static final _bareNumber = RegExp(
    r'(?<![\w.,$\-/#:+*])\d+(?:,\d{3})*(?:[.,]\d+)?(?![\w*#]|[.,/:\-]\d)',
  );
  static final _amountBefore = _re(
    r'\b(?:amount|amt|send|pay|cash[ \-]?in|cash[ \-]?deposit|deposit|airtime|'
    r'top[ \-]?up|juice|put|transfer|float)\b(?: +(?:is|of|for|worth))?[ :=\-]*$',
  );
  static final _amountAfter = _re('^ *(?:to|for|into|kuna)\\b');

  static final _agentToAgent = _re(r'\bagent (?:to|2) agent\b');
  static final _labelledAgent = _re(
    r'\bagent(?: *(?:code|no|number|num|id)\b)?[ :#.=\-]*(?:is +)?(\d+)'
    r'(?![A-Za-z\d]|[.,\-]\d)',
  );
  static final _labelledCode = _re(
    r'\b(?:code|to)\b[ :#.=\-]*(?:is +)?(\d{4,})(?![A-Za-z\d]|[.,\-]\d)',
  );
  static final _bareCode = RegExp(
    r'(?<![\w.,$\-/#:+*])\d{4,}(?![\w*#]|[.,/:\-]\d)',
  );

  static final _senderWord = _re(r'\b(?:from|sender|depositor|sent by)\b');
  static final _recipientWord = _re(
    r'\b(?:to|recipient|receiver|beneficiary|into)\b',
  );
  static final _roleAfter = _re(
    r'^ *(?:\( *(?:the +)?|is +(?:the +)?|= *)'
    r'(?:(sender|depositor)|(recipient|receiver|beneficiary))\b *\)?',
  );

  static final _confirmation = _re(
    r'\btxn *id\b|\bapproval *code\b|\bnew (?:wallet )?balance\b|'
    r'\bcash-? ?in sent to\b|\btransfer confirmation\b|\bcommission balance\b',
  );

  static final _intentCashIn = _re(r'\bcash[ \-]?in\b');
  static final _intentDeposit = _re(r'\bdeposit\b');
  static final _intentAirtime = _re(r'\b(?:airtime|top[ \-]?up|juice)\b');
  static final _intentAgent = _re(
    r'\bagent (?:to|2) agent\b|\bfloat\b|'
    r'\bagent(?: *(?:code|no|number|num|id)\b)?[ :#.=\-]*(?:is +)?\d{4,}',
  );
  static final _intentCashOut = _re(r'\bcash[ \-]?out\b');

  PasteReading read(String raw, ShortcodeMethod method) {
    if (raw.length > maxLength) {
      return const PasteReading(issues: {PasteIssue.tooLong});
    }
    final original = raw
        .replaceAll(_invisible, '')
        .replaceAll(_spaces, ' ')
        .replaceAll('\r', '\n')
        .replaceAll(_dashes, '-');
    final issues = <PasteIssue>{};
    var text = original;

    void claim(RegExp pattern) {
      text = text.replaceAllMapped(pattern, (m) => _used * m[0]!.length);
    }

    final intents = _readIntents(original, issues);
    // A code can come before or after its label. In a security message
    // only explicitly marked money is safe to extract.
    if (_secret.hasMatch(original)) {
      final amounts = <int>{};
      _readMoney(text, issues, (number) {
        final value = _wholeDollars(number, issues);
        if (value != null) amounts.add(value);
      });
      return PasteReading(amounts: amounts.toList(), issues: issues);
    }
    claim(_labelledReference);
    claim(_bareReference);
    claim(_agentToAgent);

    final agentCodes = <String>[];
    void addCode(String digits) {
      final code = _builder.normalizedValidTarget(
        method: ShortcodeMethod.agentToAgent,
        rawTarget: digits,
      );
      if (code == null) {
        if (digits.length > 6) issues.add(PasteIssue.agentCodeLength);
      } else if (!agentCodes.contains(code)) {
        agentCodes.add(code);
      }
    }

    text = text.replaceAllMapped(_labelledAgent, (m) {
      final digits = m[1]!;
      // `agent 0770000000` is a phone number, and `agent 25` is an amount.
      if (digits.length < 4 || _phone.hasMatch(digits)) return m[0]!;
      addCode(digits);
      return _who * m[0]!.length;
    });

    final phones = _readPhones(text, original);
    text = text.replaceAllMapped(_phone, (m) => _who * m[0]!.length);
    claim(_dateOrTime);

    text = text.replaceAllMapped(_phoneLike, (m) {
      final digits = m[0]!.replaceAll(RegExp(r'\D'), '');
      final startsLikePhone = RegExp(r'^(?:07|2637)').hasMatch(digits);
      final isBroken = method.needsAgentCode
          ? startsLikePhone && digits.length >= 7
          : (startsLikePhone && digits.length >= 5) || digits.length >= 7;
      if (!isBroken) return m[0]!;
      issues.add(PasteIssue.malformedNumber);
      return _used * m[0]!.length;
    });

    claim(_notSentBefore);
    claim(_notSentAfter);

    final amounts = <int>[];
    void addAmount(String number) {
      final value = _wholeDollars(number, issues);
      if (value != null && !amounts.contains(value)) amounts.add(value);
    }

    text = _readMoney(text, issues, addAmount);

    if (method.needsAgentCode && agentCodes.isEmpty) {
      final labelled = _labelledCode.allMatches(text).toList();
      final found = labelled.isNotEmpty
          ? [for (final m in labelled) (m, m[1]!)]
          : [for (final m in _bareCode.allMatches(text)) (m, m[0]!)];
      for (final (match, digits) in found) {
        addCode(digits);
        text = text.replaceRange(
          match.end - digits.length,
          match.end,
          _who * digits.length,
        );
      }
    }

    if (amounts.isEmpty &&
        !issues.contains(PasteIssue.nonUsdAmount) &&
        !issues.contains(PasteIssue.unclearAmount) &&
        !issues.contains(PasteIssue.fractionalAmount)) {
      _readUnmarkedAmounts(text).forEach(addAmount);
    }

    return PasteReading(
      phones: phones,
      agentCodes: agentCodes,
      amounts: amounts,
      issues: issues,
      intents: intents,
      looksLikeConfirmation: _confirmation.hasMatch(original),
    );
  }

  Set<ShortcodeMethod> _readIntents(String text, Set<PasteIssue> issues) {
    if (_intentCashOut.hasMatch(text)) issues.add(PasteIssue.cashOut);
    return {
      if (_intentCashIn.hasMatch(text)) ShortcodeMethod.cashIn,
      if (_intentDeposit.hasMatch(text)) ShortcodeMethod.cashDeposit,
      if (_intentAirtime.hasMatch(text)) ShortcodeMethod.airtime,
      if (_intentAgent.hasMatch(text)) ShortcodeMethod.agentToAgent,
    };
  }

  List<PhoneCandidate> _readPhones(String text, String original) {
    final roles = <String, PasteRole?>{};
    var from = 0;
    for (final match in _phone.allMatches(text)) {
      final value = _builder.normalizedValidPhone(match[0]!);
      if (value == null) continue;

      final after = _roleAfter.firstMatch(original.substring(match.end));
      final role = after != null
          ? (after[1] != null ? PasteRole.sender : PasteRole.recipient)
          : _roleBefore(original.substring(from, match.start));
      from = match.end + (after?.end ?? 0);

      // The same number labelled both ways is not a clear label.
      roles[value] = !roles.containsKey(value) || roles[value] == role
          ? role
          : null;
    }
    return [
      for (final entry in roles.entries)
        PhoneCandidate(entry.key, role: entry.value),
    ];
  }

  /// Reads the label that leads straight into a number: `from`, `Recipient:`,
  /// `to Sample Customer`. At most three words may stand in between.
  PasteRole? _roleBefore(String text) {
    final senders = _senderWord.allMatches(text).toList();
    final recipients = _recipientWord.allMatches(text).toList();
    final lastSender = senders.isEmpty ? -1 : senders.last.end;
    final lastRecipient = recipients.isEmpty ? -1 : recipients.last.end;
    final last = lastSender > lastRecipient ? lastSender : lastRecipient;
    if (last < 0) return null;
    if (lastSender >= 0 && lastRecipient >= 0) {
      final first = lastSender < lastRecipient ? lastSender : lastRecipient;
      final lastStart = lastSender > lastRecipient
          ? senders.last.start
          : recipients.last.start;
      // `from Sample to 077…` is clear. `sender to 077…` is not.
      if (!RegExp('[A-Za-z0-9]').hasMatch(text.substring(first, lastStart))) {
        return null;
      }
    }
    final between = text.substring(last);
    if (RegExp(r'[A-Za-z0-9]+').allMatches(between).length > 3) return null;
    return lastSender > lastRecipient ? PasteRole.sender : PasteRole.recipient;
  }

  String _readMoney(
    String text,
    Set<PasteIssue> issues,
    void Function(String number) addAmount,
  ) {
    final masked = text.replaceAllMapped(_money, (match) {
      final m = match as RegExpMatch;
      final rest = text.substring(m.end);
      final isOther =
          m.namedGroup('other') != null ||
          m.namedGroup('other2') != null ||
          _otherFollows.hasMatch(rest);
      final negative = RegExp(
        r'(?:^|[\s(])-$',
      ).hasMatch(text.substring(0, m.start));
      if (isOther) {
        issues.add(PasteIssue.nonUsdAmount);
      } else if (negative || _continues.hasMatch(rest)) {
        issues.add(PasteIssue.unclearAmount);
      } else {
        addAmount(m.namedGroup('before') ?? m.namedGroup('after')!);
      }
      return _used * m[0]!.length;
    });
    // `$75k` and friends: a currency sign in front of something unreadable.
    if (_currencyLeftover.hasMatch(masked)) {
      issues.add(PasteIssue.unclearAmount);
    }
    return masked;
  }

  /// A number without a currency counts only where the wording makes it the
  /// amount: `cash in 75`, `75 to 077…`, or `077… 75` with nothing after it.
  List<String> _readUnmarkedAmounts(String text) {
    final found = <String>[];
    for (final match in _bareNumber.allMatches(text)) {
      final before = text.substring(0, match.start);
      final after = text.substring(match.end);
      if (_amountBefore.hasMatch(before) ||
          _amountAfter.hasMatch(after) ||
          (RegExp('$_who[ \\n,:\\-]*\$').hasMatch(before) &&
              RegExp(r'^[ .,;]*(?:\n|$)').hasMatch(after))) {
        found.add(match[0]!);
      }
    }
    return found;
  }

  int? _wholeDollars(String number, Set<PasteIssue> issues) {
    final match = RegExp(
      r'^(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d+))?$',
    ).firstMatch(number);
    final whole = match?[1]?.replaceAll(',', '');
    if (whole == null ||
        whole.length > 6 ||
        (whole.length > 1 && whole.startsWith('0'))) {
      issues.add(PasteIssue.unclearAmount);
      return null;
    }
    final cents = match![2];
    if (cents != null && !RegExp(r'^0{1,2}$').hasMatch(cents)) {
      issues.add(PasteIssue.fractionalAmount);
      return null;
    }
    final value = _builder.validAmount(whole);
    if (value == null) issues.add(PasteIssue.unclearAmount);
    return value;
  }
}
