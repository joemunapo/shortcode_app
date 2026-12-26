import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortcode/core/platform/secure_store.dart';
import 'package:shortcode/features/ledger/data/ledger_store.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';
import 'package:shortcode/features/settings/app_settings.dart';

import 'support/harness.dart';

class _BrokenStore extends MemorySecureStore {
  @override
  Future<void> write(String name, String? value) async =>
      throw const FileSystemException('full');
}

class _IntermittentStore extends MemorySecureStore {
  bool failNextWrite = true;

  @override
  Future<void> write(String name, String? value) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw const FileSystemException('full');
    }
    await super.write(name, value);
  }
}

void main() {
  test('records and shifts come back after a restart', () async {
    final app = TestApp();
    await app.seedDay();
    final again = LedgerStore(app.store, clock: app.clock.call);
    await again.load();
    expect(
      [for (final e in again.entries) e.toJson()],
      [for (final e in app.ledger.entries) e.toJson()],
    );
    expect(
      [for (final s in again.shifts) s.toJson()],
      [for (final s in app.ledger.shifts) s.toJson()],
    );
  });

  test('message text is never stored', () async {
    final app = TestApp();
    await app.seedDay();
    final stored = app.store.documents.values.join();
    expect(stored, isNot(contains('sent to')));
    expect(stored, isNot(contains('COMM')));
    expect(stored, isNot(contains('Transfer Confirmation')));
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      expect('${prefs.get(key)}', isNot(contains('DEMO')));
    }
  });

  test('a damaged document does not lose the others', () async {
    final app = TestApp();
    await app.seedDay();
    app.store.documents['entries-2026-11'] = '{broken';
    final again = LedgerStore(app.store, clock: app.clock.call);
    await again.load();
    expect(again.loadFailed, isTrue);
    expect(again.entries, hasLength(app.ledger.entries.length));
  });

  test('a full phone is reported', () async {
    final app = TestApp(store: _BrokenStore());
    await app.ledger.load();
    await app.ledger.recordCashOut(amountMinor: 100);
    expect(app.ledger.saveFailed, isTrue);
  });

  test(
    'a later shift save retries a failed Cash Out before clearing the warning',
    () async {
      final app = TestApp(store: _IntermittentStore());
      await app.ledger.recordCashOut(amountMinor: 2500);
      expect(app.ledger.saveFailed, isTrue);
      await app.ledger.startShift(shop: 'Demo', cashier: 'Demo');
      expect(app.ledger.saveFailed, isFalse);
      final again = LedgerStore(app.store);
      await again.load();
      expect(again.entries.single.amountMinor, 2500);
    },
  );

  test('old records go, but not from a report that is kept', () async {
    final app = TestApp();
    await app.ledger.load();
    app.clock.now = DateTime.utc(2026, 6, 1);
    await app.ledger.recordCashOut(amountMinor: 100);
    app.clock.now = DateTime.utc(2026, 11, 1);
    final kept = await app.ledger.recordCashOut(amountMinor: 200);
    app.clock.now = at(18, 0);
    await app.ledger.purgeOlderThan(3);
    expect(app.ledger.entries.map((e) => e.id), [kept.id]);
    await app.ledger.deleteAll();
    expect(app.ledger.entries, isEmpty);
    expect(app.store.documents, isEmpty);
  });

  test('one reference is not recorded twice by hand', () async {
    final app = TestApp();
    await app.ledger.load();
    await app.ledger.recordCashOut(amountMinor: 100, reference: 'co-demo-1');
    expect(app.ledger.withReference(' CO-DEMO-1 '), isA<LedgerEntry>());
  });

  test('the Cash In limit is kept and must make sense', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings();
    await settings.load();
    expect(settings.cashInMaxUsd, 500);
    await settings.setCashInMaxUsd(250);
    expect(() => settings.setCashInMaxUsd(0), throwsArgumentError);
    final again = AppSettings();
    await again.load();
    expect(again.cashInMaxUsd, 250);
    SharedPreferences.setMockInitialValues({'cash_in_max_usd': -5});
    final damaged = AppSettings();
    await damaged.load();
    expect(damaged.cashInMaxUsd, 500);
  });
}
