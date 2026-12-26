import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/platform/sms_inbox.dart';
import '../../shortcode/data/saved_targets_repository.dart';
import '../../shortcode/domain/saved_target.dart';
import '../domain/ledger_entry.dart';
import '../domain/sms_match.dart';
import 'ledger_store.dart';

/// The Android inbox holds pending messages while the app is closed. Only a
/// durable ledger write may advance the cursor. Retrying a batch is safe.
class AutomaticImport extends ChangeNotifier {
  AutomaticImport(this.ledger, this.inbox);

  final LedgerStore ledger;
  final SmsInbox inbox;
  bool get enabled => ledger.inboxCursor != null;
  bool denied = false;
  bool failed = false;
  bool _stopped = false;
  bool _disposed = false;
  bool _again = false;
  Future<void>? _running;

  Future<void> enable() async {
    if (enabled || _disposed) return;
    denied = failed = false;
    try {
      if (!await inbox.permission(ask: true)) {
        denied = true;
      } else {
        if (_disposed) return;
        await ledger.setInboxCursor((
          since: ledger.now().millisecondsSinceEpoch,
          after: 0,
        ));
        _stopped = false;
        await refresh();
      }
    } on Exception {
      failed = true;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> disable() async {
    _stopped = true;
    await _running;
    try {
      await inbox.listen(null);
      await ledger.setInboxCursor(null);
      failed = false;
    } on Exception {
      failed = true;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() {
    if (_disposed || _stopped || !enabled) return Future.value();
    _again = true;
    return _running ??= _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    try {
      while (_again && !_stopped && !_disposed && enabled) {
        _again = false;
        if (!await inbox.permission()) {
          denied = true;
          await inbox.listen(null);
          await ledger.setInboxCursor(null);
          break;
        }
        if (_stopped || _disposed) break;
        denied = false;
        await inbox.listen(refresh);
        await _scan();
        failed = false;
      }
    } on Exception {
      failed = true;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _scan() async {
    final saved = SavedTargetsRepository();
    final names = {
      for (final type in TargetType.values)
        for (final target in await saved.load(type))
          if (target.isNamed) target.value: target.name,
    };
    while (enabled && !_stopped && !_disposed) {
      if (ledger.loadFailed || ledger.saveFailed) throw const FormatException();
      final cursor = ledger.inboxCursor!;
      final batch = await inbox.read(cursor.since, cursor.after);
      if (batch.isEmpty) return;
      var after = cursor.after;
      for (final message in batch) {
        if (_disposed || _stopped || !enabled) return;
        if (message.id <= after) throw const FormatException();
        after = message.id;
        if (message.sender != SmsInbox.sender || message.date < cursor.since) {
          continue;
        }
        final at = DateTime.fromMillisecondsSinceEpoch(
          message.date,
          isUtc: true,
        );
        final preview = ledger.previewSms(
          message.body,
          at: at,
          nameFor: (n) => names[n],
        );
        if (!preview.sms.isRecognised ||
            preview.outcome == ImportOutcome.duplicate) {
          continue;
        }
        final candidate = preview.outcome == ImportOutcome.matched
            ? preview.candidates.single
            : null;
        await ledger.importSms(
          preview,
          source: EntrySource.smsInbox,
          at: at,
          timeSource: TimeSource.received,
          matchId: candidate != null && !candidate.occurredAt.isAfter(at)
              ? candidate.id
              : null,
        );
        if (ledger.saveFailed) throw const FormatException();
      }
      if (!enabled || _disposed || _stopped) return;
      await ledger.setInboxCursor((since: cursor.since, after: after));
      if (batch.length < 32) return;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (enabled) unawaited(inbox.listen(null).catchError((Object _) {}));
    super.dispose();
  }
}
