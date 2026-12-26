import 'shortcode_builder.dart';
import 'shortcode_method.dart';
import 'smart_paste_parser.dart';

/// What Smart Paste may do with one form field.
class PasteField<T> {
  const PasteField({
    this.options = const [],
    this.blocked = const {},
    this.current,
    this.mustCheck = false,
  });

  final List<T> options;

  /// Options that are shown but cannot be chosen, such as an amount above the
  /// Cash In limit.
  final Set<T> blocked;

  /// A different value already in the field. It is never replaced silently.
  final T? current;

  /// Something about the text means a person has to confirm the only option.
  final bool mustCheck;

  bool get isEmpty => options.isEmpty;

  bool get needsChoice =>
      options.isNotEmpty &&
      (options.length > 1 || current != null || mustCheck);

  T? get settled => options.length == 1 && !needsChoice ? options.single : null;
}

/// The outcome of one tap on Paste: fill, ask, or explain.
class SmartPastePlan {
  const SmartPastePlan({
    required this.method,
    this.sender = const PasteField(),
    this.target = const PasteField(),
    this.amount = const PasteField(),
    this.unassigned = const [],
    this.switchTo = const [],
    this.looksLikeConfirmation = false,
    this.notes = const [],
  });

  factory SmartPastePlan.from(
    PasteReading reading, {
    required ShortcodeMethod method,
    PasteRole pasteInto = PasteRole.recipient,
    String currentSender = '',
    String currentTarget = '',
    String currentAmount = '',
    int cashInMaxUsd = ShortcodeBuilder.defaultCashInMaxUsd,
  }) {
    const builder = ShortcodeBuilder();
    final notes = <String>[];

    if (reading.issues.contains(PasteIssue.tooLong)) {
      return SmartPastePlan(
        method: method,
        notes: const ['That text is too long.'],
      );
    }

    if (reading.issues.contains(PasteIssue.cashOut)) {
      return SmartPastePlan(
        method: method,
        notes: const ['Record Cash Out in Day.'],
      );
    }

    final switchTo = _switchOptions(reading, method);
    if (switchTo.isNotEmpty) {
      return SmartPastePlan(
        method: method,
        switchTo: switchTo,
        looksLikeConfirmation: reading.looksLikeConfirmation,
      );
    }

    T? different<T>(T? now, List<T> options) =>
        now != null && options.isNotEmpty && !options.every((o) => o == now)
        ? now
        : null;

    // Recipients.
    var senders = <PhoneCandidate>[];
    var targets = <PhoneCandidate>[];
    var unassigned = <String>[];
    if (method.needsSenderNumber) {
      senders = [
        for (final p in reading.phones)
          if (p.role == PasteRole.sender) p,
      ];
      targets = [
        for (final p in reading.phones)
          if (p.role == PasteRole.recipient) p,
      ];
      final unlabelled = [
        for (final p in reading.phones)
          if (p.role == null) p,
      ];
      if (reading.phones.length == 1 && unlabelled.length == 1) {
        // One unlabelled number goes where the person tapped Paste.
        (pasteInto == PasteRole.sender ? senders : targets).addAll(unlabelled);
      } else if (reading.phones.length > 1 &&
          (unlabelled.isNotEmpty ||
              senders.length != 1 ||
              targets.length != 1)) {
        unassigned = [for (final p in reading.phones) p.value];
        senders = [];
        targets = [];
      }
    } else if (!method.needsAgentCode) {
      targets = reading.phones
          .where((p) => p.role != PasteRole.sender)
          .toList();
      if (targets.isEmpty && reading.phones.isNotEmpty) {
        return SmartPastePlan(
          method: method,
          notes: const ['Paste the recipient’s number.'],
        );
      }
    }

    final brokenNumber = reading.issues.contains(PasteIssue.malformedNumber);
    if (brokenNumber) {
      notes.add('One number is incomplete.');
    }
    PasteField<String> phoneField(List<PhoneCandidate> found, String now) {
      final options = [for (final p in found) p.value];
      final current = now.trim().isEmpty
          ? null
          : builder.normalizePhoneCandidate(now);
      return PasteField(
        options: options,
        current: different(current, options),
        mustCheck: brokenNumber || found.any((p) => !p.isEconet),
      );
    }

    final PasteField<String> target;
    if (method.needsAgentCode) {
      target = PasteField(
        options: reading.agentCodes,
        current: different(
          currentTarget.trim().isEmpty ? null : currentTarget.trim(),
          reading.agentCodes,
        ),
      );
      if (reading.issues.contains(PasteIssue.agentCodeLength)) {
        notes.add('Agent codes have 4 to 6 digits.');
      }
    } else {
      target = phoneField(targets, currentTarget);
    }

    if ([...senders, ...targets].any((p) => !p.isEconet) ||
        (unassigned.isNotEmpty && reading.phones.any((p) => !p.isEconet))) {
      notes.add('Not an Econet number. Check it.');
    }

    // Amount.
    var amounts = reading.amounts;
    final blocked = {
      for (final a in amounts)
        if (builder.exceedsCashInMax(method, a, cashInMaxUsd)) a,
    };
    if (blocked.isNotEmpty) {
      notes.add(
        'USD ${blocked.join(' and USD ')} is above your USD $cashInMaxUsd limit.',
      );
      if (amounts.length == blocked.length) amounts = const [];
    }
    final money = [
      if (reading.issues.contains(PasteIssue.nonUsdAmount))
        'Only USD amounts can be used.',
      if (reading.issues.contains(PasteIssue.fractionalAmount))
        'Only whole dollars can be used.',
      if (reading.issues.contains(PasteIssue.unclearAmount))
        'One amount was not clear.',
    ];
    notes.addAll(money);

    return SmartPastePlan(
      method: method,
      sender: phoneField(senders, currentSender),
      target: target,
      amount: PasteField(
        options: amounts,
        blocked: blocked,
        current: different(
          currentAmount.trim().isEmpty
              ? null
              : builder.validAmount(currentAmount),
          amounts,
        ),
        mustCheck: money.isNotEmpty,
      ),
      unassigned: unassigned,
      looksLikeConfirmation: reading.looksLikeConfirmation,
      notes: notes,
    );
  }

  final ShortcodeMethod method;
  final PasteField<String> sender;
  final PasteField<String> target;
  final PasteField<int> amount;

  /// Cash Deposit numbers whose roles the text does not make clear.
  final List<String> unassigned;

  /// The text belongs to another transaction type. Only a tap may switch.
  final List<ShortcodeMethod> switchTo;
  final bool looksLikeConfirmation;
  final List<String> notes;

  bool get foundNothing =>
      sender.isEmpty &&
      target.isEmpty &&
      amount.isEmpty &&
      unassigned.isEmpty &&
      switchTo.isEmpty;

  bool get needsReview =>
      !foundNothing &&
      (looksLikeConfirmation ||
          unassigned.isNotEmpty ||
          sender.needsChoice ||
          target.needsChoice ||
          amount.needsChoice);

  static List<ShortcodeMethod> _switchOptions(
    PasteReading reading,
    ShortcodeMethod method,
  ) {
    final hasPhone = reading.phones.isNotEmpty;
    final hasCode = reading.agentCodes.isNotEmpty;
    if (!hasPhone && !hasCode && reading.amounts.isEmpty) return const [];

    if (reading.intents.isNotEmpty && !reading.intents.contains(method)) {
      return [
        for (final m in ShortcodeMethod.values)
          if (reading.intents.contains(m)) m,
      ];
    }
    if (method.needsAgentCode && !hasCode && hasPhone) {
      return [
        ShortcodeMethod.cashIn,
        ShortcodeMethod.airtime,
        if (reading.phones.length > 1) ShortcodeMethod.cashDeposit,
      ];
    }
    if (!method.needsAgentCode && !hasPhone && hasCode) {
      return const [ShortcodeMethod.agentToAgent];
    }
    return const [];
  }
}
