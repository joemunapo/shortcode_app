import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/core/platform/native_phone_service.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';

import 'support/harness.dart';

const _sims = [
  DialSim(id: 'a', slot: 0, carrier: 'Network A'),
  DialSim(id: 'b', slot: 1, carrier: 'Network B'),
];

void main() {
  Future<void> fillCashIn(WidgetTester tester, String amount) async {
    await tester.tapText('Cash In');
    await tester.enterText(tester.formFields.at(0), sampleNumber);
    await tester.enterText(tester.formFields.at(1), amount);
    await tester.pumpAndSettle();
  }

  testWidgets('Dial runs the code once and records it as waiting', (
    tester,
  ) async {
    final app = TestApp();
    await tester.pumpApp(app);
    await fillCashIn(tester, '25');
    await tester.tapText('Dial EcoCash');
    expect(app.phone.calls, ['*153*1*1*770000000*25#']);
    expect(app.phone.openedInDialer, isEmpty);
    expect(app.ledger.entries.single.status, EntryStatus.awaiting);
    expect(tester.fieldText(0), isEmpty);
    expect(tester.fieldText(1), isEmpty);
  });

  testWidgets('a second tap while dialling does nothing', (tester) async {
    final app = TestApp();
    final calling = Completer<void>();
    app.phone.hold = calling.future;
    await tester.pumpApp(app);
    await fillCashIn(tester, '25');
    final button = find.widgetWithText(ElevatedButton, 'Dial EcoCash');
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(find.text('Dialling…'), findsOneWidget);
    expect(app.phone.calls, hasLength(1));
    calling.complete();
    await tester.pumpAndSettle();
    expect(app.phone.calls, hasLength(1));
  });

  testWidgets('permission off: nothing is recorded or opened by itself', (
    tester,
  ) async {
    final app = TestApp();
    app.phone.failure = const DialException(DialFailure.permissionDenied);
    await tester.pumpApp(app);
    await fillCashIn(tester, '25');
    await tester.tapText('Dial EcoCash');
    expect(find.text('Phone permission is off'), findsOneWidget);
    expect(app.phone.openedInDialer, isEmpty);
    expect(app.ledger.entries, isEmpty);
    await tester.tapText('Open phone dialler');
    expect(app.phone.openedInDialer, ['*153*1*1*770000000*25#']);
    expect(app.phone.calls, hasLength(1), reason: 'it never tries again');
    expect(app.ledger.entries, isEmpty);
    expect(tester.fieldText(1), '25', reason: 'the form is kept');
  });

  testWidgets('a call that fails says so and is not recorded', (tester) async {
    final app = TestApp();
    app.phone.failure = const DialException(DialFailure.failed);
    await tester.pumpApp(app);
    await fillCashIn(tester, '25');
    await tester.tapText('Dial EcoCash');
    expect(find.text('Couldn’t dial'), findsOneWidget);
    expect(app.ledger.entries, isEmpty);
  });

  testWidgets('two SIMs: choosing one never dials', (tester) async {
    final app = TestApp();
    app.phone
      ..status = const DialStatus(canCall: true, sims: _sims)
      ..failure = const DialException(DialFailure.chooseSim, sims: _sims);
    await tester.pumpApp(app);
    await fillCashIn(tester, '25');
    await tester.tapText('Dial EcoCash');
    expect(find.text('Choose your EcoCash SIM'), findsOneWidget);
    await tester.tap(find.text('SIM 2'));
    await tester.pumpAndSettle();
    await tester.tapText('Use SIM 2');
    expect(app.phone.calls, hasLength(1));
    app.phone.failure = null;
    await tester.tapText('Dial EcoCash');
    expect(app.phone.simIds.last, 'b');
    expect(app.ledger.entries, hasLength(1));
  });

  testWidgets('a tablet without a SIM explains why it can’t dial', (
    tester,
  ) async {
    final app = TestApp();
    app.phone.status = const DialStatus(hasPhoneLine: false);
    await tester.pumpApp(app, size: const Size(1280, 800));
    expect(find.text('Dial EcoCash'), findsNothing);
    expect(
      find.textContaining('This device can’t dial.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('the same dial again warns but still works', (tester) async {
    final app = TestApp();
    await tester.pumpApp(app);
    await fillCashIn(tester, '25');
    await tester.tapText('Dial EcoCash');
    await fillCashIn(tester, '25');
    expect(
      find.text('Dialled at 18:00. Check for the SMS first.'),
      findsOneWidget,
    );
    expect(tester.canDial, isTrue);
    await fillCashIn(tester, '26');
    expect(find.textContaining('Check for the SMS first.'), findsNothing);
  });

  group('Cash In limit', () {
    testWidgets('500 dials and 501 does not', (tester) async {
      final app = TestApp();
      await tester.pumpApp(app);
      await fillCashIn(tester, '500');
      expect(tester.canDial, isTrue);
      await fillCashIn(tester, '501');
      expect(find.text('Enter USD 500 or less.'), findsOneWidget);
      expect(tester.canDial, isFalse);
      expect(app.phone.calls, isEmpty);
    });

    testWidgets('a new limit applies straight away', (tester) async {
      final app = TestApp();
      await tester.pumpApp(app);
      await tester.tapText('Settings');
      await tester.tapText('Cash In limit');
      await tester.enterText(find.byType(TextField).last, '0');
      await tester.tapText('Save');
      expect(find.text('Enter 1 to 99999.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '50');
      await tester.tapText('Save');
      await tester.tapText('Dial');
      await fillCashIn(tester, '51');
      expect(find.text('Enter USD 50 or less.'), findsOneWidget);
      await fillCashIn(tester, '50');
      expect(tester.canDial, isTrue);
    });

    testWidgets('Agent to Agent does not use it', (tester) async {
      final app = TestApp();
      await tester.pumpApp(app);
      await tester.enterText(tester.formFields.at(0), '01234');
      await tester.enterText(tester.formFields.at(1), '900');
      await tester.pumpAndSettle();
      await tester.tapText('Dial EcoCash');
      expect(app.phone.calls, ['*153*3*01234*900#']);
    });
  });

  testWidgets('Repeat fills the number, not the amount', (tester) async {
    final app = TestApp();
    await app.seedDay();
    await tester.pumpApp(app);
    await tester.tapText('Activity');
    await tester.tap(find.text('\$25.00'));
    await tester.pumpAndSettle();
    await tester.tapText('Repeat');
    expect(tester.fieldText(0), sampleNumber);
    expect(tester.fieldText(1), isEmpty);
    expect(app.phone.calls, isEmpty);
  });
}
