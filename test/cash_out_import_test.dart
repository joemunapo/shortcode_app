import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/features/day/domain/shift.dart';
import 'package:shortcode/features/ledger/data/ledger_store.dart';
import 'package:shortcode/features/ledger/domain/ecocash_sms_parser.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';
import 'package:shortcode/features/ledger/domain/payment_proof.dart';
import 'package:shortcode/features/ledger/domain/sms_match.dart';

import 'support/harness.dart';

void main() {
  const parser = EcoCashSmsParser();
  const reference = 'CO250101.1200.T0000001';

  test(
    'pasted Cash Out increases wallet, reduces drawer and reconciles',
    () async {
      final app = TestApp();
      app.clock.now = at(11, 0);
      await app.ledger.startShift(
        shop: 'Test',
        cashier: 'Demo',
        openingCash: 30000,
        openingWallet: WalletReading(
          90926,
          BalanceSource.checked,
          app.clock.now,
        ),
      );
      app.clock.now = at(12, 0);
      final entry = await app.import(cashOutSms, app.clock.now);
      expect(entry.kind, EntryKind.cashOut);
      expect(entry.status, EntryStatus.confirmed);
      expect(entry.number, sampleNumber2);
      expect(entry.name, 'Sample Customer');
      expect(entry.reference, reference);
      expect(entry.cashMinor, -20000);
      expect(entry.walletMinor, 20000);
      expect(app.ledger.lastBalance?.walletBalanceMinor, 110926);
      final totals = app.ledger.reconcile(
        app.ledger.openShift!,
        countedCash: 10000,
        closingWallet: 110926,
      );
      expect(totals.cashOutConfirmed, 1);
      expect(totals.cashOut, 20000);
      expect(totals.cashIn, 0);
      expect(totals.isReconciled, isTrue);
      final proof = PaymentProof.of(entry)!.toDocument().text;
      expect(proof, contains('From: Sample Customer'));
      expect(proof, isNot(contains('Recipient')));
      expect(proof, isNot(contains('770000001')));
      expect(proof, isNot(contains('1,109.26')));
      expect(app.store.documents.values.join(), isNot(contains(cashOutSms)));
      final reopened = LedgerStore(app.store);
      await reopened.load();
      expect(reopened.entries.single.reference, reference);
      expect(
        reopened.previewSms(cashOutSms, at: app.clock.now).outcome,
        ImportOutcome.duplicate,
      );
    },
  );

  test('capitalisation, line wraps, local and international numbers', () {
    for (final phone in [
      '770000001',
      '0770000001',
      '+263770000001',
      '263770000001',
    ]) {
      final varied = cashOutSms
          .replaceFirst('770000001', phone)
          .replaceFirst('CashOut', 'Cash Out')
          .replaceFirst(' - ', '–\n')
          .replaceFirst('1,109', '1 109')
          .toUpperCase();
      final sms = parser.parse(varied);
      expect(sms.kind, EntryKind.cashOut);
      expect(sms.isRecognised, isTrue);
      expect(sms.walletBalanceMinor, 110926);
      expect(sms.name, 'Sample Customer');
    }
  });

  test('only successful, complete, consistent incoming payments qualify', () {
    for (final bad in [
      cashOutSms.replaceFirst('was successful', 'was unsuccessful'),
      cashOutSms.replaceFirst('was successful', 'failed'),
      cashOutSms.replaceFirst('transferred from', 'transferred to'),
      cashOutSms.replaceFirst('200.00', '0.00'),
      cashOutSms.replaceFirst('USD 1,109.26', 'ZWG 1,109.26'),
      cashOutSms.replaceFirst(reference, '0770000000'),
      cashOutSms.replaceFirst('SAMPLE CUSTOMER', 'SAMPLE 0770000001'),
      cashOutSms.replaceFirst('SAMPLE CUSTOMER', 'PIN 1234'),
      cashOutSms.replaceFirst('770000001', '0000'),
      cashOutSms.split('Txn ID').first,
      '$cashOutSms Reversed.',
    ]) {
      expect(parser.parse(bad).isRecognised, isFalse);
    }
    expect(
      parser.parse(transferSms('200.00', 'MP-DEMO-123', '1,109.26')).kind,
      EntryKind.floatFunding,
    );
  });

  test(
    'same reference matches a manual Cash Out and conflicting facts stay out',
    () async {
      final app = TestApp();
      await app.ledger.recordCashOut(amountMinor: 20000, reference: reference);
      final entry = await app.import(cashOutSms, app.clock.now);
      expect(entry.source, EntrySource.manual);
      expect(entry.status, EntryStatus.confirmed);
      expect(entry.number, sampleNumber2);
      expect(app.ledger.entries, hasLength(1));
      for (final changed in [
        cashOutSms.replaceFirst('770000001', '770000002'),
        cashOutSms.replaceFirst('200.00', '201.00'),
      ]) {
        final preview = app.ledger.previewSms(changed, at: app.clock.now);
        expect(preview.outcome, ImportOutcome.conflict);
        final review = await app.import(changed, app.clock.now);
        expect(review.counts, isFalse);
      }
      expect(app.ledger.entries.where((e) => e.counts), hasLength(1));
    },
  );

  testWidgets('shared confirmation shows sender and waits for Save', (
    tester,
  ) async {
    final app = TestApp();
    app.phone.sharedText = cashOutSms;
    await tester.pumpApp(app);
    expect(find.text('Recognised'), findsOneWidget);
    expect(find.text('From'), findsOneWidget);
    expect(find.text('Sample Customer'), findsOneWidget);
    expect(app.ledger.entries, isEmpty);
    await tester.tapText('Save');
    expect(app.ledger.entries.single.smsSource, EntrySource.smsShared);
    expect(app.ledger.entries.single.status, EntryStatus.confirmed);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Share proof'), findsOneWidget);
  });

  test(
    'different references with the same amount are separate Cash Outs',
    () async {
      final app = TestApp();
      await app.ledger.load();
      await app.import(cashOutSms, at(11, 0));
      await app.import(
        cashOutSms.replaceFirst(reference, 'CO250101.1201.T0000002'),
        at(11, 1),
      );
      expect(app.ledger.entries.where((e) => e.counts), hasLength(2));
    },
  );

  testWidgets('amount alone lets the agent choose a separate Cash Out', (
    tester,
  ) async {
    final app = TestApp();
    await app.ledger.recordCashOut(amountMinor: 20000);
    app.phone.sharedText = cashOutSms;
    await tester.pumpApp(app);
    expect(find.text('Already recorded this Cash Out?'), findsOneWidget);
    await tester.tapText('New Cash Out');
    await tester.tapText('Save');
    expect(app.ledger.entries.where((e) => e.counts), hasLength(2));
    expect(app.byReference(reference).status, EntryStatus.confirmed);
  });
}
