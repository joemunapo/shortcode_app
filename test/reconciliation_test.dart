import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/features/day/domain/reconciliation.dart';
import 'package:shortcode/features/day/domain/shift.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';

import 'support/harness.dart';

void main() {
  late TestApp app;
  setUp(() async {
    app = TestApp();
    await app.ledger.load();
  });

  Future<void> open({int? cash = 12000, int? wallet = 50000}) {
    app.clock.now = at(7, 58);
    return app.ledger.startShift(
      shop: 'Sample Shop',
      cashier: 'S.C.',
      openingCash: cash,
      openingWallet: wallet == null
          ? null
          : WalletReading(wallet, BalanceSource.checked, at(7, 58)),
    );
  }

  Future<void> cashIn(int usd, String reference, DateTime time) async {
    await app.dial(sampleNumber, usd, time);
    await app.import(cashInSms('$usd.00', reference, '1.00'), time);
  }

  Reconciliation sums({int? counted, int? wallet}) => app.ledger.reconcile(
    app.ledger.shifts.last,
    countedCash: counted,
    closingWallet: wallet,
  );

  test('500 to 400 with 300 Cash In implies 200 Cash Out', () async {
    await open();
    await cashIn(300, 'CI-DEMO-0001', at(10, 0));
    app.clock.now = at(11, 0);
    await app.ledger.recordCashOut(amountMinor: 18000);
    final r = sums(counted: 22000, wallet: 40000);
    expect(r.expectedCash, 24000);
    expect(r.cashVariance, -2000);
    expect(r.impliedCashOut, 20000);
    expect(r.unreconciled, 2000);
    expect(r.isReconciled, isFalse);
    expect(r.cashOut, 18000, reason: 'the implied figure is never recorded');
    app.clock.now = at(11, 30);
    await app.ledger.recordCashOut(amountMinor: 2000);
    expect(sums(counted: 22000, wallet: 40000).isReconciled, isTrue);
  });

  test(
    'a drawer correction revises cash without changing wallet totals',
    () async {
      await open(cash: 10000);
      await cashIn(25, 'CI-DEMO-0001', at(9, 0));
      app.clock.now = at(10, 0);
      await app.ledger.closeShift(
        countedCash: 10000,
        closingWallet: null,
        note: '',
      );
      await app.ledger.setCashFlow(
        app.byReference('CI-DEMO-0001').id,
        Flow.none,
      );
      final reports = app.ledger.lastClosedShift!.revisions;
      expect(reports.first.expectedCash, 12500);
      expect(reports.last.expectedCash, 10000);
      expect(reports.last.cashVariance, 0);
      expect(reports.last.cashIn, 2500);
      expect(sums(wallet: 47500).impliedCashOut, 0);
    },
  );

  test('missing openings stay unknown, not zero', () async {
    await open(cash: null, wallet: null);
    await cashIn(100, 'CI-DEMO-0001', at(10, 0));
    final r = sums(counted: 10000, wallet: 40000);
    expect(r.expectedCash, isNull);
    expect(r.cashVariance, isNull);
    expect(r.impliedCashOut, isNull);
    expect(r.unreconciled, isNull);
    expect(r.isReconciled, isFalse);
  });

  test('zero is a real count', () async {
    await open(cash: 0, wallet: 0);
    final r = sums(counted: 0, wallet: 0);
    expect(r.expectedCash, 0);
    expect(r.isReconciled, isTrue);
  });

  test('waiting, unmatched, reversed and ZWG amounts are left out', () async {
    await open();
    await app.dial(sampleNumber, 40, at(9, 0));
    await app.import(cashInSms('20.00', 'CI-DEMO-0002', '1.00'), at(9, 5));
    await cashIn(50, 'CI-DEMO-0003', at(9, 10));
    await app.ledger.markReversed(app.byReference('CI-DEMO-0003').id);
    await app.import(
      cashInSms('70.00', 'CI-DEMO-0004', '1.00', currency: 'ZWG'),
      at(9, 20),
    );
    final r = sums();
    expect(r.cashIn, 0);
    expect(r.unresolved, hasLength(2));
  });

  test('float received changes the wallet, not customer Cash In', () async {
    await open();
    await app.import(transferSms('100.00', 'MP-DEMO-0001', '600.00'), at(9, 0));
    final r = sums(wallet: 60000);
    expect(r.cashIn, 0);
    expect(r.otherWallet, 10000);
    expect(r.impliedCashOut, 0);
  });

  test(
    'float that the opening balance includes is not counted again',
    () async {
      app.clock.now = at(8, 0);
      await app.import(
        transferSms('100.00', 'MP-DEMO-0001', '100.00'),
        at(8, 0),
      );
      await app.ledger.startShift(
        shop: '',
        cashier: '',
        openingCash: 0,
        openingWallet: WalletReading(10000, BalanceSource.lastSms, at(8, 0)),
      );
      final r = sums(wallet: 10000);
      expect(r.movements, isEmpty);
      expect(r.impliedCashOut, 0);
    },
  );

  test('a movement can touch the drawer and the wallet', () async {
    await open();
    app.clock.now = at(12, 0);
    await app.ledger.recordMovement(
      kind: EntryKind.bankDeposit,
      amountMinor: 5000,
      cash: Flow.out,
      wallet: Flow.into,
    );
    final r = sums(wallet: 55000);
    expect(r.expectedCash, 7000);
    expect(r.impliedCashOut, 0);
  });

  test('a shift can run past midnight', () async {
    app.clock.now = at(20, 0);
    await app.ledger.startShift(
      shop: '',
      cashier: '',
      openingCash: 0,
      openingWallet: null,
    );
    await cashIn(10, 'CI-DEMO-0001', at(23, 59));
    await cashIn(15, 'CI-DEMO-0002', at(0, 5, day: 27));
    app.clock.now = at(2, 0, day: 27);
    final closed = await app.ledger.closeShift(
      countedCash: 2500,
      closingWallet: null,
      note: '',
    );
    expect(closed!.revisions.single.cashIn, 2500);
    expect(closed.revisions.single.cashVariance, 0);
    await cashIn(99, 'CI-DEMO-0003', at(3, 0, day: 27));
    expect(app.ledger.shift(closed.id)!.revisions, hasLength(1));
  });

  test('a late SMS adds a revision and keeps the shared one', () async {
    await open();
    await cashIn(300, 'CI-DEMO-0001', at(10, 0));
    await app.dial(sampleNumber, 20, at(15, 0));
    app.clock.now = at(18, 2);
    final closed = (await app.ledger.closeShift(
      countedCash: 44000,
      closingWallet: WalletReading(18000, BalanceSource.checked, at(18, 0)),
      note: 'Counted twice',
    ))!;
    await app.ledger.markReportShared(closed.id, 1);
    app.clock.now = at(18, 40);
    await app.import(cashInSms('20.00', 'CI-DEMO-0002', '1.00'), at(15, 1));

    final revisions = app.ledger.shift(closed.id)!.revisions;
    expect(revisions.map((r) => r.number), [1, 2]);
    expect(revisions.first.cashIn, 30000);
    expect(revisions.first.isReconciled, isFalse);
    expect(revisions.first.sharedAt, isNotNull);
    expect(revisions.last.cashIn, 32000);
    expect(revisions.last.isReconciled, isTrue);
    expect(revisions.last.sharedAt, isNull);
  });

  test('sharing again does not add a revision', () async {
    await open();
    app.clock.now = at(18, 0);
    final closed = (await app.ledger.closeShift(
      countedCash: 12000,
      closingWallet: null,
      note: '',
    ))!;
    await app.ledger.markReportShared(closed.id, 1);
    await app.ledger.markReportShared(closed.id, 1);
    expect(app.ledger.shift(closed.id)!.revisions, hasLength(1));
  });
}
