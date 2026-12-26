import 'package:flutter/material.dart' hide Flow;
import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/features/day/domain/shift.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';

import 'support/harness.dart';

void main() {
  testWidgets('opening a shift shows a hidden balance only on request', (
    tester,
  ) async {
    final app = TestApp(prefs: {'hide_balance': true});
    await app.ledger.load();
    await app.import(transferSms('20.00', 'MP-DEMO-1', '320.00'), at(8, 0));
    await tester.pumpApp(app);
    await tester.tapText('Day');
    await tester.tapText('Open shift');
    expect(tester.fieldText(3), isEmpty);
    await tester.tapText('From SMS');
    expect(tester.fieldText(3), '320.00');
  });

  testWidgets('open, record, close and share a day', (tester) async {
    final app = TestApp();
    await app.ledger.load();
    app.clock.now = at(7, 55);
    await app.import(
      transferSms('500.00', 'MP-DEMO-0001', '500.00'),
      at(7, 55),
    );
    app.clock.now = at(7, 58);
    await tester.pumpApp(app);
    await tester.tapText('Day');
    await tester.tapText('Open shift');
    expect(tester.fieldText(3), '500.00', reason: 'from the last SMS');
    await tester.enterText(tester.formFields.at(0), 'Sample Shop');
    await tester.enterText(tester.formFields.at(2), '12x');
    await tester.tapText('Start shift');
    expect(find.text('Enter an amount like 120.00.'), findsOneWidget);
    await tester.enterText(tester.formFields.at(2), '120');
    await tester.tapText('Start shift');
    expect(app.ledger.openShift!.openingCash, 12000);
    expect(app.ledger.openShift!.openingWallet!.source, BalanceSource.lastSms);

    app.clock.now = at(9, 0);
    await tester.tapText('Record Cash Out');
    await tester.enterText(tester.formFields.at(0), '20');
    await tester.tapText('Save Cash Out');
    expect(find.text('Expected cash'), findsOneWidget);
    expect(find.text('120 − 20'), findsOneWidget);
    expect(app.phone.calls, isEmpty, reason: 'recording never dials');

    app.clock.now = at(18, 0);
    await tester.tapText('Close shift');
    expect(tester.fieldText(1), isEmpty, reason: 'no balance since opening');
    expect(find.text('Unknown'), findsWidgets);
    await tester.enterText(tester.formFields.at(0), '80');
    await tester.enterText(tester.formFields.at(1), '540');
    await tester.pumpAndSettle();
    expect(
      find.text('USD 20.00 short. Did you miss a Cash Out?'),
      findsOneWidget,
    );
    await tester.tapText('Add Cash Out');
    await tester.enterText(find.byType(TextField).last, 'CO-DEMO-1');
    await tester.enterText(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          )
          .first,
      '20',
    );
    await tester.tapText('Save Cash Out');
    expect(find.text('Reconciled'), findsOneWidget);
    final close = find.widgetWithText(ElevatedButton, 'Close shift');
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.text('End-of-day report'), findsOneWidget);
    expect(app.phone.sharedImages, isEmpty, reason: 'never sent by itself');
    await tester.runAsync(() async {
      await tester.tap(find.text('Share report'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(app.phone.sharedImages.single.name, 'daily-report.png');
    expect(app.ledger.shifts.single.revisions.single.sharedAt, isNotNull);
  });

  testWidgets('a late SMS shows what changed', (tester) async {
    final app = TestApp();
    await app.seedDay();
    await app.ledger.closeShift(
      countedCash: 22000,
      closingWallet: WalletReading(40000, BalanceSource.checked, at(18, 0)),
      note: '',
    );
    app.clock.now = at(18, 40);
    await app.import(
      cashInSms('40.00', 'CI-DEMO-0010', '260.00', name: 'SAMPLE PERSON'),
      at(13, 53),
    );
    await tester.pumpApp(app);
    await tester.tapText('Day');
    await tester.tapText('Report');
    expect(find.text('This day changed after closing.'), findsOneWidget);
    expect(find.text('was \$300.00'), findsOneWidget);
    expect(find.text('Revision 1 · 18:00'), findsOneWidget);
    expect(find.text('Revision 2 · 18:40'), findsOneWidget);
  });

  testWidgets('a movement can affect cash and wallet', (tester) async {
    final app = TestApp();
    await app.seedDay();
    await tester.pumpApp(app);
    await tester.tapText('Day');
    await tester.tapText('Movement');
    await tester.tapText('Bank deposit');
    await tester.enterText(find.byType(TextField).last, '50');
    await tester.tapText('Wallet in');
    await tester.tapText('Save movement');
    final saved = app.ledger.entries.first;
    expect(saved.kind, EntryKind.bankDeposit);
    expect(saved.cash, Flow.out);
    expect(saved.wallet, Flow.into);
    expect(saved.status, EntryStatus.manual);
  });

  testWidgets('importing a shared message', (tester) async {
    final app = TestApp();
    await app.dial(sampleNumber, 25, at(13, 36));
    app.clock.now = at(13, 37);
    app.phone.sharedText = cashInSms('25.00', 'CI-DEMO-0001', '376.26');
    await tester.pumpApp(app);
    expect(find.text('Recognised'), findsOneWidget);
    expect(find.text('Matches your 13:36 dial.'), findsOneWidget);
    expect(app.ledger.entries.single.status, EntryStatus.awaiting);
    await tester.tapText('Save');
    expect(app.ledger.entries.single.status, EntryStatus.confirmed);
    expect(app.ledger.entries.single.smsSource, EntrySource.smsShared);
    expect(find.text('Share proof'), findsOneWidget);
  });

  testWidgets('a code message does not stay on screen', (tester) async {
    final app = TestApp();
    app.phone.sharedText = 'Your OTP is 123456';
    await tester.pumpApp(app);
    expect(
      find.text('PIN and code messages can’t be imported.'),
      findsOneWidget,
    );
    expect(find.textContaining('123456'), findsNothing);
  });
}
