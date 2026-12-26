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

/// Records without an SMS that agree on type, currency and amount and are at
/// most a day older. A dial after [at] cannot have caused the message.
List<LedgerEntry> findCandidates(
  Iterable<LedgerEntry> entries, {
  required EntryKind kind,
  required Currency currency,
  required int amountMinor,
  required DateTime at,
}) {
  const window = Duration(hours: 24);
  return [
    for (final e in entries)
      if (!e.hasSms &&
          (e.status == EntryStatus.awaiting ||
              e.status == EntryStatus.manual ||
              e.status == EntryStatus.notCompleted) &&
          e.reference == null &&
          e.kind == kind &&
          e.wallet == kind.usualWallet &&
          e.currency == currency &&
          e.amountMinor == amountMinor &&
          !e.occurredAt.isAfter(at.add(const Duration(minutes: 1))) &&
          at.difference(e.occurredAt) <= window)
        e,
  ];
}

String? _simple(String? name) {
  final simple = name?.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return simple == null || simple.isEmpty ? null : simple;
}
