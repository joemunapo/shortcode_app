import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/money.dart';
import '../../../core/platform/secure_store.dart';
import '../../day/domain/day_report.dart';
import '../../day/domain/reconciliation.dart';
import '../../day/domain/shift.dart';
import '../domain/ecocash_sms_parser.dart';
import '../domain/ledger_entry.dart';
import '../domain/sms_match.dart';

/// All local records: dial attempts, imported confirmations, manual records
/// and shifts. Entries are stored in one encrypted document per month.
class LedgerStore extends ChangeNotifier {
  LedgerStore(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final SecureStore _store;
  final DateTime Function() _clock;
  static const _parser = EcoCashSmsParser();
  static const _shiftsDocument = 'shifts';
  static const _inboxDocument = 'sms-inbox';
  ({int since, int after})? _inboxCursor;

  /// Opt-in time and last processed Android row, encrypted and never backed up.
  ({int since, int after})? get inboxCursor => _inboxCursor;

  Future<void> setInboxCursor(({int since, int after})? value) async {
    await load();
    if (!_canSave) throw const FormatException();
    final write = _writes.then(
      (_) => _store.write(
        _inboxDocument,
        value == null ? null : jsonEncode([value.since, value.after]),
      ),
    );
    _writes = write.catchError((Object _) {});
    await write;
    _inboxCursor = value;
  }

  static const _entriesPrefix = 'entries-';

  final Map<String, LedgerEntry> _entries = {};
  List<LedgerEntry> _sorted = const [];
  List<Shift> _shifts = [];
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  final Map<String, String?> _pendingWrites = {};

  bool _isLoaded = false;
  bool _loadFailed = false;
  bool _saveFailed = false;
  bool _canSave = true;

  bool get isLoaded => _isLoaded;

  /// Stored records could not be opened. Dialling still works.
  bool get loadFailed => _loadFailed;
  bool get saveFailed => _saveFailed;

  /// Newest first.
  List<LedgerEntry> get entries => _sorted;
  List<Shift> get shifts => List.unmodifiable(_shifts);

  Shift? get openShift =>
      _shifts.isNotEmpty && _shifts.last.isOpen ? _shifts.last : null;
  Shift? get lastClosedShift {
    for (final shift in _shifts.reversed) {
      if (!shift.isOpen) return shift;
    }
    return null;
  }

  DateTime now() => _clock().toUtc();

  LedgerEntry? entry(String id) => _entries[id];

  Shift? shift(String id) {
    for (final shift in _shifts) {
      if (shift.id == id) return shift;
    }
    return null;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final documents = await _store.readAll();
      for (final MapEntry(:key, :value) in documents.entries) {
        if (key == SecureStore.damagedMarker) {
          _loadFailed = true;
          continue;
        }
        try {
          _readDocument(key, value);
        } catch (_) {
          // Keep what could not be read instead of saving over it.
          _loadFailed = true;
          await _store.write('unreadable-$key', value);
        }
      }
    } catch (_) {
      // Storage itself is unavailable. Saving now could replace good records,
      // so this session keeps its records in memory only.
      _loadFailed = true;
      _canSave = false;
    }
    _isLoaded = true;
    _changed();
  }

  void _readDocument(String name, String value) {
    if (name == _inboxDocument) {
      final cursor = (jsonDecode(value) as List).cast<int>();
      if (cursor.length != 2 || cursor.first <= 0 || cursor.last < 0) {
        throw const FormatException();
      }
      _inboxCursor = (since: cursor.first, after: cursor.last);
    } else if (name.startsWith(_entriesPrefix)) {
      final entries = [
        for (final json in jsonDecode(value) as List<dynamic>)
          LedgerEntry.fromJson(json as Map<String, dynamic>),
      ];
      for (final entry in entries) {
        _entries[entry.id] = entry;
      }
    } else if (name == _shiftsDocument) {
      _shifts = [
        for (final json in jsonDecode(value) as List<dynamic>)
          Shift.fromJson(json as Map<String, dynamic>),
      ];
    }
  }

  void _changed() {
    _sorted = List.unmodifiable(
      _entries.values.toList()..sort((a, b) {
        final byTime = b.occurredAt.compareTo(a.occurredAt);
        return byTime != 0 ? byTime : b.createdAt.compareTo(a.createdAt);
      }),
    );
    notifyListeners();
  }

  static final _random = Random.secure();

  String _newId(DateTime at) =>
      '${at.microsecondsSinceEpoch.toRadixString(36)}-'
      '${_random.nextInt(1 << 32).toRadixString(36)}';

  static String _documentFor(LedgerEntry entry) {
    final t = entry.createdAt;
    return '$_entriesPrefix${t.year}-${t.month.toString().padLeft(2, '0')}';
  }

  /// Applies changes in memory, revises closed reports they touch, and saves.
  Future<void> _commit({
    Iterable<LedgerEntry> put = const [],
    Iterable<LedgerEntry> remove = const [],
    bool shifts = false,
  }) {
    final documents = <String>{};
    for (final entry in remove) {
      if (_entries.remove(entry.id) != null) documents.add(_documentFor(entry));
    }
    for (final entry in put) {
      _entries[entry.id] = entry;
      documents.add(_documentFor(entry));
    }
    final revised = _reviseClosedShifts();
    _changed();
    return _save(documents, shifts: shifts || revised);
  }

  Future<void> _save(Set<String> documents, {required bool shifts}) {
    if (!_canSave) return Future.value();
    final values = <String, String?>{
      for (final name in documents) name: _encodeEntries(name),
      if (shifts)
        _shiftsDocument: jsonEncode([for (final s in _shifts) s.toJson()]),
    };
    return _writes = _writes.then((_) async {
      try {
        // Retry failed documents, using the newest snapshot of each one.
        _pendingWrites.addAll(values);
        while (_pendingWrites.isNotEmpty) {
          final name = _pendingWrites.keys.first;
          await _store.write(name, _pendingWrites[name]);
          _pendingWrites.remove(name);
        }
        if (_saveFailed) {
          _saveFailed = false;
          notifyListeners();
        }
      } catch (_) {
        _saveFailed = true;
        notifyListeners();
      }
    });
  }

  String? _encodeEntries(String document) {
    final list = [
      for (final e in _entries.values)
        if (_documentFor(e) == document) e.toJson(),
    ];
    return list.isEmpty ? null : jsonEncode(list);
  }

  /// A late SMS or a corrected record never edits a closed report. It adds
  /// the next revision, and the earlier ones stay as they were.
  bool _reviseClosedShifts() {
    var changed = false;
    for (var i = 0; i < _shifts.length; i++) {
      final shift = _shifts[i];
      if (shift.isOpen || shift.revisions.isEmpty) continue;
      final report = DayReport.of(
        shift,
        Reconciliation.of(shift, _entries.values),
        number: shift.revisions.last.number + 1,
        createdAt: now(),
      );
      if (report.hasSameFigures(shift.revisions.last)) continue;
      _shifts[i] = shift.withRevisions([...shift.revisions, report]);
      changed = true;
    }
    return changed;
  }

  // Dialling

  /// Stores a dial attempt. It says nothing about payment.
  Future<LedgerEntry> recordAttempt({
    required EntryKind kind,
    required int amountMinor,
    required String number,
    String? sender,
  }) async {
    final at = now();
    await load();
    final entry = LedgerEntry(
      id: _newId(at),
      kind: kind,
      status: EntryStatus.awaiting,
      source: EntrySource.dial,
      createdAt: at,
      occurredAt: at,
      timeSource: TimeSource.dialled,
      amountMinor: amountMinor,
      cash: kind.usualCash,
      wallet: kind.usualWallet,
      number: number,
      sender: sender,
    );
    await _commit(put: [entry]);
    return entry;
  }

  /// A dial to the same number for the same amount that is still unanswered.
  LedgerEntry? recentAttempt(EntryKind kind, String number, int amountMinor) {
    final since = now().subtract(const Duration(minutes: 15));
    for (final e in _sorted) {
      if (e.status == EntryStatus.awaiting &&
          e.kind == kind &&
          e.number == number &&
          e.amountMinor == amountMinor &&
          e.occurredAt.isAfter(since)) {
        return e;
      }
    }
    return null;
  }

  Future<void> remove(String id) async {
    await load();
    final entry = _entries[id];
    if (entry != null) await _commit(remove: [entry]);
  }

  // SMS

  ImportPreview previewSms(
    String text, {
    required DateTime at,
    String? Function(String number)? nameFor,
  }) =>
      matchSms(_parser.parse(text), _entries.values, at: at, nameFor: nameFor);

  /// Saves what [preview] found. [matchId] picks the record it confirms, and
  /// null creates a separate entry. Duplicates and rejected text save nothing.
  Future<LedgerEntry?> importSms(
    ImportPreview preview, {
    required EntrySource source,
    required DateTime at,
    required TimeSource timeSource,
    String? matchId,
  }) async {
    if (!_isLoaded) await load();
    final sms = preview.sms;
    if (sms.reference != null && preview.outcome != ImportOutcome.duplicate) {
      final fresh = matchSms(sms, _entries.values, at: at);
      if (fresh.outcome == ImportOutcome.duplicate) return fresh.existing;
      // Only an exact reference and amount can identify a Cash Out without
      // a choice. The cashier may have recorded it after the SMS arrived.
      if (sms.kind == EntryKind.cashOut &&
          fresh.outcome == ImportOutcome.matched) {
        matchId = fresh.candidates.single.id;
      } else if (fresh.outcome == ImportOutcome.conflict) {
        preview = fresh;
        matchId = null;
      } else if (matchId != null &&
          !fresh.candidates.any((e) => e.id == matchId) &&
          _entries[matchId]?.hasSms == true) {
        matchId = null;
      }
    }
    switch (preview.outcome) {
      case ImportOutcome.duplicate:
        return preview.existing;
      case ImportOutcome.rejected:
        return null;
      case _:
    }
    final stamp = now();
    final match = matchId == null ? null : _entries[matchId];
    final LedgerEntry entry;
    if (match != null && sms.isRecognised) {
      entry = _confirm(match, sms, source, stamp);
    } else {
      final status = switch (preview.outcome) {
        ImportOutcome.conflict ||
        ImportOutcome.incomplete => EntryStatus.needsReview,
        // A customer initiates Cash Out. No outgoing dial is expected.
        // An unlinked manual entry may already count, so wait for review.
        ImportOutcome.ambiguous
            when sms.kind == EntryKind.cashOut &&
                source == EntrySource.smsInbox =>
          EntryStatus.unmatched,
        _ when sms.kind == EntryKind.cashOut => EntryStatus.confirmed,
        // Money arriving, or a commission balance, was never dialled here.
        _
            when sms.kind == EntryKind.floatFunding ||
                sms.kind == EntryKind.commissionBalance =>
          EntryStatus.confirmed,
        _ => EntryStatus.unmatched,
      };
      entry = LedgerEntry(
        id: _newId(stamp),
        kind: sms.kind,
        status: status,
        source: source,
        createdAt: stamp,
        occurredAt: at,
        timeSource: timeSource,
        currency: sms.currency ?? Currency.usd,
        amountMinor: sms.amountMinor,
        cash: sms.kind.usualCash,
        wallet: sms.kind.usualWallet,
        reference: sms.reference,
        name: sms.name,
        number: sms.number,
        commissionMinor: sms.commissionMinor,
        walletBalanceMinor: sms.walletBalanceMinor,
        commissionBalanceMinor: sms.commissionBalanceMinor,
        smsSource: source,
        smsAt: stamp,
        reviewReason: switch (preview.outcome) {
          ImportOutcome.conflict => ReviewReason.conflict,
          ImportOutcome.incomplete => ReviewReason.incomplete,
          _ => null,
        },
      );
    }
    await _commit(put: [entry], remove: [?preview.replaces]);
    return entry;
  }

  static LedgerEntry _confirm(
    LedgerEntry record,
    EcoCashSms sms,
    EntrySource source,
    DateTime stamp,
  ) => record.copyWith(
    status: EntryStatus.confirmed,
    reference: sms.reference,
    name: sms.name,
    number: sms.number,
    commissionMinor: sms.commissionMinor,
    walletBalanceMinor: sms.walletBalanceMinor,
    smsSource: source,
    smsAt: stamp,
  );

  /// Records an unmatched SMS could belong to.
  List<LedgerEntry> candidatesFor(LedgerEntry unmatched) =>
      unmatched.amountMinor == null
      ? const []
      : findCandidates(
          _sorted,
          kind: unmatched.kind,
          currency: unmatched.currency,
          amountMinor: unmatched.amountMinor!,
          at: unmatched.occurredAt,
        );

  Future<void> matchUnmatched(String unmatchedId, String recordId) async {
    final sms = _entries[unmatchedId], record = _entries[recordId];
    if (sms == null ||
        record == null ||
        sms.status != EntryStatus.unmatched ||
        !candidatesFor(sms).any((e) => e.id == recordId)) {
      return;
    }
    await _commit(
      put: [
        record.copyWith(
          status: EntryStatus.confirmed,
          reference: sms.reference,
          name: sms.name,
          number: sms.number,
          commissionMinor: sms.commissionMinor,
          walletBalanceMinor: sms.walletBalanceMinor,
          smsSource: sms.smsSource,
          smsAt: sms.smsAt,
        ),
      ],
      remove: [sms],
    );
  }

  /// The agent says an unmatched SMS is a real transaction made elsewhere.
  Future<void> acceptUnmatched(String id) =>
      _setStatus(id, EntryStatus.confirmed, from: {EntryStatus.unmatched});

  // Manual records and corrections

  Future<LedgerEntry> recordCashOut({
    required int amountMinor,
    String? reference,
    bool checkedInEcoCash = false,
  }) => _recordManual(
    kind: EntryKind.cashOut,
    amountMinor: amountMinor,
    cash: Flow.out,
    wallet: Flow.into,
    reference: reference,
    checked: checkedInEcoCash,
  );

  Future<LedgerEntry> recordMovement({
    required EntryKind kind,
    required int amountMinor,
    required Flow cash,
    required Flow wallet,
  }) => _recordManual(
    kind: kind,
    amountMinor: amountMinor,
    cash: cash,
    wallet: wallet,
  );

  Future<LedgerEntry> _recordManual({
    required EntryKind kind,
    required int amountMinor,
    required Flow cash,
    required Flow wallet,
    String? reference,
    bool checked = false,
  }) async {
    final at = now();
    await load();
    final tidy = reference?.trim().toUpperCase();
    final entry = LedgerEntry(
      id: _newId(at),
      kind: kind,
      status: EntryStatus.manual,
      source: EntrySource.manual,
      createdAt: at,
      occurredAt: at,
      timeSource: TimeSource.entered,
      amountMinor: amountMinor,
      cash: cash,
      wallet: wallet,
      reference: tidy == null || tidy.isEmpty ? null : tidy,
      checkedInEcoCash: checked,
    );
    await _commit(put: [entry]);
    return entry;
  }

  /// A record that already carries [reference], so it is not entered twice.
  LedgerEntry? withReference(String reference) {
    final tidy = reference.trim().toUpperCase();
    if (tidy.isEmpty) return null;
    for (final e in _sorted) {
      if (e.reference == tidy && e.currency == Currency.usd) return e;
    }
    return null;
  }

  Future<void> markNotCompleted(String id) =>
      _setStatus(id, EntryStatus.notCompleted, from: {EntryStatus.awaiting});

  Future<void> markAwaiting(String id) =>
      _setStatus(id, EntryStatus.awaiting, from: {EntryStatus.notCompleted});

  Future<void> markReversed(String id) => _setStatus(
    id,
    EntryStatus.reversed,
    from: {EntryStatus.confirmed, EntryStatus.manual, EntryStatus.disputed},
  );

  Future<void> markDisputed(String id) => _setStatus(
    id,
    EntryStatus.disputed,
    from: {EntryStatus.confirmed, EntryStatus.manual},
  );

  Future<void> _setStatus(
    String id,
    EntryStatus status, {
    required Set<EntryStatus> from,
  }) async {
    final entry = _entries[id];
    if (entry == null || !from.contains(entry.status)) return;
    await _commit(
      put: [
        entry.copyWith(
          status: status,
          previousStatus: () =>
              status == EntryStatus.reversed || status == EntryStatus.disputed
              ? (entry.previousStatus ?? entry.status)
              : null,
        ),
      ],
    );
  }

  /// Takes a reversed or disputed mark off again.
  Future<void> restore(String id) async {
    final entry = _entries[id];
    final previous = entry?.previousStatus;
    if (entry == null || previous == null) return;
    await _commit(
      put: [entry.copyWith(status: previous, previousStatus: () => null)],
    );
  }

  Future<void> setCashFlow(String id, Flow cash) async {
    final entry = _entries[id];
    if (entry == null || entry.cash == cash) return;
    await _commit(put: [entry.copyWith(cash: cash)]);
  }

  // Balances

  /// Wallet balances seen in SMS, oldest first. Not a live balance.
  List<LedgerEntry> balances(Currency currency) => [
    for (final e in _sorted.reversed)
      if (e.walletBalanceMinor != null &&
          e.currency == currency &&
          e.status != EntryStatus.needsReview)
        e,
  ];

  LedgerEntry? get lastBalance {
    final seen = balances(Currency.usd);
    return seen.isEmpty ? null : seen.last;
  }

  // Shifts

  Future<Shift> startShift({
    required String shop,
    required String cashier,
    int? openingCash,
    WalletReading? openingWallet,
  }) async {
    await load();
    final open = openShift;
    if (open != null) return open;
    final at = now();
    final shift = Shift(
      id: _newId(at),
      shop: shop,
      cashier: cashier,
      openedAt: at,
      openingCash: openingCash,
      openingWallet: openingWallet,
    );
    _shifts = [..._shifts, shift];
    await _commit(shifts: true);
    return shift;
  }

  Reconciliation reconcile(
    Shift shift, {
    int? countedCash,
    int? closingWallet,
  }) => Reconciliation.of(
    shift,
    _entries.values,
    countedCash: countedCash,
    closingWallet: closingWallet,
  );

  Future<Shift?> closeShift({
    required int? countedCash,
    required WalletReading? closingWallet,
    required String note,
  }) async {
    final open = openShift;
    if (open == null) return null;
    final at = now();
    final closed = open.close(
      at: at,
      countedCash: countedCash,
      closingWallet: closingWallet,
      note: note.trim(),
    );
    final report = DayReport.of(
      closed,
      Reconciliation.of(closed, _entries.values),
      number: 1,
      createdAt: at,
    );
    final result = closed.withRevisions([report]);
    _shifts = [..._shifts.sublist(0, _shifts.length - 1), result];
    await _commit(shifts: true);
    return result;
  }

  Future<void> markReportShared(String shiftId, int number) async {
    _shifts = [
      for (final s in _shifts)
        s.id != shiftId
            ? s
            : s.withRevisions([
                for (final r in s.revisions)
                  r.number == number ? r.markShared(now()) : r,
              ]),
    ];
    await _commit(shifts: true);
  }

  // Retention

  /// Drops records and reports older than [months].
  Future<void> purgeOlderThan(int months) async {
    await load();
    final today = now();
    final limit = DateTime.utc(today.year, today.month - months, today.day);
    final keptShifts = [
      for (final s in _shifts)
        if (s.isOpen || !s.closedAt!.isBefore(limit)) s,
    ];
    // A kept report still needs every record it was made from.
    final old = [
      for (final e in _entries.values)
        if (e.occurredAt.isBefore(limit) &&
            e.createdAt.isBefore(limit) &&
            !keptShifts.any((s) => s.covers(e.occurredAt)))
          e,
    ];
    if (old.isEmpty && keptShifts.length == _shifts.length) return;
    final documents = {for (final e in old) _documentFor(e)};
    for (final e in old) {
      _entries.remove(e.id);
    }
    _shifts = keptShifts;
    _changed();
    await _save(documents, shifts: true);
  }

  /// Deletes every local record. EcoCash's own records are not affected.
  Future<void> deleteAll() async {
    await load();
    _entries.clear();
    _inboxCursor = null;
    _shifts = [];
    _loadFailed = false;
    _changed();
    _writes = _writes.then((_) async {
      try {
        _pendingWrites.clear();
        await _store.deleteAll();
        _canSave = true;
        _saveFailed = false;
        notifyListeners();
      } catch (_) {
        _saveFailed = true;
        notifyListeners();
      }
    });
    await _writes;
  }
}
