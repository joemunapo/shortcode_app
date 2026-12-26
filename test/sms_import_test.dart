import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/core/money.dart';
import 'package:shortcode/features/ledger/domain/ecocash_sms_parser.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';
import 'package:shortcode/features/ledger/domain/sms_match.dart';

import 'support/harness.dart';

void main() {
  late TestApp app;
  setUp(() async {
    app = TestApp();
    await app.ledger.load();
  });

  ImportPreview preview(String text, [DateTime? time]) =>
      app.ledger.previewSms(text, at: time ?? app.clock.now);

  group('reading a message', () {
    const parser = EcoCashSmsParser();

    test('Cash In', () {
      final sms = parser.parse(
        cashInSms('1,025.50', 'CI-DEMO-0001', '1 376.26'),
      );
      expect(sms.isRecognised, isTrue);
      expect(sms.kind, EntryKind.cashIn);
      expect(sms.amountMinor, 102550);
      expect(sms.commissionMinor, 10);
      expect(sms.walletBalanceMinor, 137626);
      expect(sms.name, 'Sample Customer');
      expect(sms.reference, 'CI-DEMO-0001');
    });

    test('float received', () {
      final sms = parser.parse(transferSms('500.00', 'MP-DEMO-0002', '523.26'));
      expect(sms.kind, EntryKind.floatFunding);
      expect(sms.agentCode, '00001');
      expect(sms.walletBalanceMinor, 52326);
    });

    test('commission balance is not a payment', () {
      final sms = parser.parse(
        'Commission Balance USD 12.40 and Txn ID CB-DEMO-0003',
      );
      expect(sms.kind, EntryKind.commissionBalance);
      expect(sms.amountMinor, isNull);
      expect(sms.commissionBalanceMinor, 1240);
    });

    test('an oversized amount cannot break the import preview', () {
      const amount = '12345678901234567890.00';
      for (final message in [
        'USD $amount Cash In sent to Demo',
        cashInSms(amount, 'CI-DEMO-1', '50.00'),
        transferSms('25.00', 'MP-DEMO-1', amount),
        'Commission Balance USD $amount and Txn ID CB-DEMO-1',
      ]) {
        expect(preview(message).sms.isRecognised, isFalse);
      }
    });

    test('two currencies in one message are not a confirmation', () {
      final text = cashInSms(
        '25.00',
        'CI-DEMO-0001',
        '100.00',
      ).replaceFirst('balance: USD', 'balance: ZWG');
      expect(parser.parse(text).verdict, SmsVerdict.incomplete);
    });

    for (final text in [
      cashInSms('25.00', 'CI-DEMO-1', '75.00', name: 'DEMO PIN 4455'),
      'Your OTP is 123456. Do not share it.',
      'Enter PIN 1234 to confirm USD 25.00',
      'EcoCash verification code 998877',
    ]) {
      test('a secret is refused: ${text.split(' ').first}', () {
        final result = preview(text);
        expect(result.sms.verdict, SmsVerdict.secret);
        expect(result.outcome, ImportOutcome.rejected);
        expect(result.sms.amountMinor, isNull);
        expect(result.sms.reference, isNull);
      });
    }

    test('a phone number cannot be a proof reference', () {
      final result = preview(cashInSms('25.00', '0770000000', '75.00'));
      expect(result.outcome, ImportOutcome.rejected);
    });

    test('a phone number in the recipient cannot appear in proof', () {
      final result = preview(
        cashInSms('25.00', 'CI-DEMO-1', '75.00', name: 'DEMO 0770000000'),
      );
      expect(result.outcome, ImportOutcome.rejected);
    });

    for (final text in ['', 'Hello', 'You won USD 500.00! Call now', '€€€']) {
      test('unknown text is refused: "$text"', () {
        expect(preview(text).outcome, ImportOutcome.rejected);
      });
    }
  });

  group('matching', () {
    test('one recent dial of the same amount is confirmed', () async {
      final dialled = await app.dial(sampleNumber, 25, at(13, 36));
      final saved = await app.import(
        cashInSms('25.00', 'CI-DEMO-0001', '376.26'),
        at(13, 37),
      );
      expect(saved.id, dialled.id);
      expect(saved.status, EntryStatus.confirmed);
      expect(saved.occurredAt, at(13, 36));
      expect(app.ledger.entries, hasLength(1));
    });

    test(
      'a failed dial needs a choice even when the saved name agrees',
      () async {
        final failed = await app.dial(sampleNumber, 25, at(13, 35));
        await app.ledger.markNotCompleted(failed.id);
        await app.dial(sampleNumber2, 25, at(13, 40));
        final result = app.ledger.previewSms(
          cashInSms('25.00', 'CI-DEMO-1', '100.00'),
          at: at(13, 41),
          nameFor: (n) => n == sampleNumber ? 'Sample Customer' : null,
        );
        expect(result.outcome, ImportOutcome.ambiguous);
      },
    );

    test('conflicting names on one reference need review', () async {
      await app.import(cashInSms('25.00', 'CI-DEMO-1', '100.00'), at(13, 37));
      final result = preview(
        cashInSms('25.00', 'CI-DEMO-1', '100.00', name: 'OTHER PERSON'),
      );
      expect(result.outcome, ImportOutcome.conflict);
    });

    test(
      'matched float keeps the sending agent for duplicate checks',
      () async {
        await app.ledger.recordMovement(
          kind: EntryKind.floatFunding,
          amountMinor: 2500,
          cash: Flow.none,
          wallet: Flow.into,
        );
        final text = transferSms('25.00', 'MP-DEMO-11', '100.00');
        await app.import(text, app.clock.now);
        expect(preview(text).outcome, ImportOutcome.duplicate);
        expect(
          preview(text.replaceFirst('00001-', '00002-')).outcome,
          ImportOutcome.conflict,
        );
      },
    );

    test('incoming float cannot confirm an outgoing movement', () async {
      final outgoing = await app.ledger.recordMovement(
        kind: EntryKind.floatFunding,
        amountMinor: 2500,
        cash: Flow.none,
        wallet: Flow.out,
      );
      final incoming = await app.import(
        transferSms('25.00', 'MP-DEMO-11', '100.00'),
        app.clock.now,
      );
      expect(incoming.walletMinor, 2500);
      expect(app.ledger.entry(outgoing.id)!.walletMinor, -2500);
    });

    test('two possible dials are never guessed between', () async {
      await app.dial(sampleNumber2, 25, at(13, 30));
      await app.dial('0770000002', 25, at(13, 33));
      final result = preview(
        cashInSms('25.00', 'CI-DEMO-0001', '1.00'),
        at(13, 37),
      );
      expect(result.outcome, ImportOutcome.ambiguous);
      expect(result.candidates, hasLength(2));
    });

    test('another amount, or no dial, stays unmatched and uncounted', () async {
      await app.dial(sampleNumber, 30, at(13, 36));
      final saved = await app.import(
        cashInSms('25.00', 'CI-DEMO-0001', '1.00'),
        at(13, 37),
      );
      expect(saved.status, EntryStatus.unmatched);
      expect(saved.counts, isFalse);
    });

    test('the same message twice changes nothing', () async {
      final text = cashInSms('25.00', 'CI-DEMO-0001', '376.26');
      await app.import(text, at(13, 37));
      final again = preview('  $text \n');
      expect(again.outcome, ImportOutcome.duplicate);
      await app.ledger.importSms(
        again,
        source: EntrySource.smsShared,
        at: at(14, 0),
        timeSource: TimeSource.imported,
      );
      expect(app.ledger.entries, hasLength(1));
    });

    test('one reference with two amounts goes to review', () async {
      await app.import(
        cashInSms('25.00', 'CI-DEMO-0001', '376.26'),
        at(13, 37),
      );
      final result = preview(cashInSms('52.00', 'CI-DEMO-0001', '376.26'));
      expect(result.outcome, ImportOutcome.conflict);
      final saved = await app.import(
        cashInSms('52.00', 'CI-DEMO-0001', '376.26'),
        at(13, 40),
      );
      expect(saved.status, EntryStatus.needsReview);
      expect(saved.canShareProof, isFalse);
    });

    test(
      'a cut-off message is review only, then the full one replaces it',
      () async {
        final full = cashInSms('25.00', 'CI-DEMO-0001', '376.26');
        final partial = full.substring(0, full.indexOf('New balance'));
        expect(preview(partial).outcome, ImportOutcome.incomplete);
        final review = await app.import(partial, at(13, 37));
        expect(review.status, EntryStatus.needsReview);
        expect(review.counts, isFalse);
        final saved = await app.import(full, at(13, 38));
        expect(saved.status, isNot(EntryStatus.needsReview));
        expect(app.ledger.entries, hasLength(1));
      },
    );

    test('ZWG never matches or joins USD', () async {
      await app.dial(sampleNumber, 25, at(13, 36));
      final saved = await app.import(
        cashInSms('25.00', 'CI-DEMO-0001', '90.00', currency: 'ZWG'),
        at(13, 37),
      );
      expect(saved.currency, Currency.zwg);
      expect(saved.status, EntryStatus.unmatched);
      expect(app.ledger.balances(Currency.usd), isEmpty);
      expect(app.ledger.balances(Currency.zwg), hasLength(1));
    });

    test('a person can match an unmatched message later', () async {
      final sms = await app.import(
        cashInSms('25.00', 'CI-DEMO-0001', '376.26'),
        at(13, 37),
      );
      final record = await app.dial(sampleNumber2, 25, at(13, 36));
      expect(app.ledger.candidatesFor(sms), [record]);
      await app.ledger.matchUnmatched(sms.id, record.id);
      expect(app.ledger.entries.single.status, EntryStatus.confirmed);
      expect(app.ledger.entries.single.number, sampleNumber2);
    });
  });

  test('a dial is never a payment', () async {
    final dialled = await app.dial(sampleNumber, 25, at(13, 36));
    expect(dialled.status, EntryStatus.awaiting);
    expect(dialled.counts, isFalse);
    expect(dialled.cashMinor, 0);
    expect(dialled.walletMinor, 0);
    expect(dialled.canShareProof, isFalse);
  });

  test('a reversal leaves the totals and can be undone', () async {
    await app.dial(sampleNumber, 25, at(13, 36));
    final paid = await app.import(
      cashInSms('25.00', 'CI-DEMO-0001', '376.26'),
      at(13, 37),
    );
    await app.ledger.markReversed(paid.id);
    expect(app.ledger.entry(paid.id)!.counts, isFalse);
    expect(app.ledger.entry(paid.id)!.canShareProof, isFalse);
    await app.ledger.restore(paid.id);
    expect(app.ledger.entry(paid.id)!.status, EntryStatus.confirmed);
  });
}
