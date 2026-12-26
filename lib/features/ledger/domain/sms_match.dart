import '../../../core/money.dart';
import 'ecocash_sms_parser.dart';
import 'ledger_entry.dart';

enum ImportOutcome {
  /// Exactly one dial or manual record fits.
  matched,

  /// More than one fits, or the evidence disagrees. A person decides.
  ambiguous,

  /// Nothing fits.
  unmatched,

  /// Already stored. Nothing changes.
  duplicate,

  /// The reference is stored with different facts.
  conflict,

  /// Saved for review only.
  incomplete,

  /// Not saved at all.
  rejected,
}

class ImportPreview {
  const ImportPreview({
    required this.sms,
    required this.outcome,
    this.candidates = const [],
    this.existing,
    this.replaces,
  });

  final EcoCashSms sms;
  final ImportOutcome outcome;
  final List<LedgerEntry> candidates;
  final LedgerEntry? existing;

  /// An incomplete copy of the same message, saved for review earlier.
  final LedgerEntry? replaces;
}

/// Finds which record an SMS belongs to. [nameFor] returns the saved EcoCash
/// name for a number or agent code, when there is one.
ImportPreview matchSms(
  EcoCashSms sms,
  Iterable<LedgerEntry> entries, {
  required DateTime at,
  String? Function(String number)? nameFor,
}) {
  if (sms.verdict == SmsVerdict.unknown || sms.verdict == SmsVerdict.secret) {
    return ImportPreview(sms: sms, outcome: ImportOutcome.rejected);
  }

  final currency = sms.currency ?? Currency.usd;
  LedgerEntry? replaces;
  if (sms.reference != null) {
    final sameReference = [
      for (final e in entries)
        if (e.reference == sms.reference && e.currency == currency) e,
    ];
    for (final e in sameReference) {
      if (e.hasSms && e.kind == sms.kind && sms.hasSameFacts(e)) {
        return ImportPreview(
          sms: sms,
          existing: e,
          outcome: ImportOutcome.duplicate,
        );
      }
    }
    for (final e in sameReference) {
      if (e.reviewReason == ReviewReason.incomplete && sms.isRecognised) {
        replaces = e;
        continue;
      }
      // A manual record may already carry this reference.
      final fits =
          !e.hasSms &&
          sms.isRecognised &&
          e.kind == sms.kind &&
          (sms.kind != EntryKind.cashOut || e.status == EntryStatus.manual) &&
          e.amountMinor == sms.amountMinor;
      return ImportPreview(
        sms: sms,
        existing: e,
        candidates: [if (fits) e],
        outcome: fits ? ImportOutcome.matched : ImportOutcome.conflict,
      );
    }
  }
  if (!sms.isRecognised) {
    for (final entry in entries) {
      if (entry.status == EntryStatus.needsReview &&
          entry.hasSms &&
          entry.reference == sms.reference &&
          entry.kind == sms.kind &&
          sms.hasSameFacts(entry)) {
        return ImportPreview(
          sms: sms,
          existing: entry,
          outcome: ImportOutcome.duplicate,
        );
      }
    }
    return ImportPreview(sms: sms, outcome: ImportOutcome.incomplete);
  }
  if (sms.kind == EntryKind.commissionBalance) {
    return ImportPreview(
      sms: sms,
      outcome: ImportOutcome.unmatched,
      replaces: replaces,
    );
  }

  final candidates = findCandidates(
    entries,
    kind: sms.kind,
    currency: currency,
    amountMinor: sms.amountMinor!,
    at: at,
  );
  if (candidates.isEmpty) {
    return ImportPreview(
      sms: sms,
      outcome: ImportOutcome.unmatched,
      replaces: replaces,
    );
  }

  // A Cash Out is initiated by the customer. Amount alone does not
  // establish which hand-written record it belongs to.
  if (sms.kind == EntryKind.cashOut) {
    return ImportPreview(
      sms: sms,
      outcome: ImportOutcome.ambiguous,
      candidates: candidates,
      replaces: replaces,
    );
  }

  final smsName = _simple(sms.name);
  String? savedName(LedgerEntry e) =>
      e.number == null ? null : _simple(nameFor?.call(e.number!));
  final sameName = [
    for (final e in candidates)
      if (smsName != null && savedName(e) == smsName) e,
  ];
  if (sameName.length == 1 &&
      sameName.single.status != EntryStatus.notCompleted) {
    return ImportPreview(
      sms: sms,
      outcome: ImportOutcome.matched,
      candidates: sameName,
      replaces: replaces,
    );
  }
  final only = candidates.length == 1 ? candidates.single : null;
  final nameDisagrees = only != null && savedName(only) != null;
  final wasGivenUp = only?.status == EntryStatus.notCompleted;
  return ImportPreview(
    sms: sms,
    outcome: only != null && !nameDisagrees && !wasGivenUp
        ? ImportOutcome.matched
        : ImportOutcome.ambiguous,
    candidates: candidates,
    replaces: replaces,
  );
}

/// Unconfirmed records that agree on type, currency and amount. A cashier
/// may record a Cash Out before or after the customer sends the money.
List<LedgerEntry> findCandidates(
  Iterable<LedgerEntry> entries, {
  required EntryKind kind,
  required Currency currency,
  required int amountMinor,
  required DateTime at,
}) {
  const window = Duration(hours: 24);
  bool eligible(LedgerEntry e) {
    final age = at.difference(e.occurredAt);
    if (kind == EntryKind.cashOut) {
      return e.status == EntryStatus.manual && age.abs() <= window;
    }
    return (e.status == EntryStatus.awaiting ||
            e.status == EntryStatus.manual ||
            e.status == EntryStatus.notCompleted) &&
        age >= const Duration(minutes: -1) &&
        age <= window;
  }

  return [
    for (final e in entries)
      if (!e.hasSms &&
          e.reference == null &&
          e.kind == kind &&
          e.wallet == kind.usualWallet &&
          e.currency == currency &&
          e.amountMinor == amountMinor &&
          eligible(e))
        e,
  ];
}

String? _simple(String? name) {
  final simple = name?.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return simple == null || simple.isEmpty ? null : simple;
}
