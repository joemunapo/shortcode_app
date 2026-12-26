import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

void main() {
  late TestApp app;

  Future<void> open(WidgetTester tester, String method) async {
    app = TestApp(prefs: {});
    await tester.pumpApp(app);
    await tester.tapText(method);
  }

  Future<void> paste(WidgetTester tester, String text, {int field = 0}) async {
    tester.setClipboard(text);
    await tester.tap(find.byTooltip('Paste').at(field));
    await tester.pumpAndSettle();
    expect(app.phone.calls, isEmpty, reason: 'pasting never dials');
  }

  testWidgets('a number and amount fill both fields, marked', (tester) async {
    await open(tester, 'Cash In');
    await paste(tester, 'Send \$20 to +263 77 000 0000');
    expect(tester.fieldText(0), '0770000000');
    expect(tester.fieldText(1), '20');
    expect(find.text('Pasted'), findsNWidgets(2));
    await tester.enterText(tester.formFields.at(1), '21');
    await tester.pumpAndSettle();
    expect(find.text('Pasted'), findsOneWidget);
    await tester.tapText('Dial EcoCash');
    expect(app.phone.calls, ['*153*1*1*770000000*21#']);
  });

  testWidgets('ordinary paste cannot turn a PIN or decimal into a dial', (
    tester,
  ) async {
    await open(tester, 'Agent to Agent');
    await tester.enterText(tester.formFields.at(0), 'PIN 1234');
    await tester.enterText(tester.formFields.at(1), '25');
    await tester.pumpAndSettle();
    expect(tester.canDial, isFalse);
    await tester.enterText(tester.formFields.at(0), '01234');
    await tester.enterText(tester.formFields.at(1), '2.50');
    await tester.pumpAndSettle();
    expect(tester.canDial, isFalse);
  });

  testWidgets('typing a decimal never leaves a different dollar amount', (
    tester,
  ) async {
    await open(tester, 'Agent to Agent');
    await tester.enterText(tester.formFields.at(0), '01234');
    for (final digit in '2.50'.split('')) {
      await tester.enterText(
        tester.formFields.at(1),
        tester.fieldText(1) + digit,
      );
      await tester.pumpAndSettle();
    }
    expect(tester.fieldText(1), '2.50');
    expect(tester.canDial, isFalse);
  });

  testWidgets('an agent code keeps its leading zero', (tester) async {
    await open(tester, 'Agent to Agent');
    await paste(tester, 'agent code 01234 USD 50');
    expect(tester.fieldText(0), '01234');
    expect(tester.fieldText(1), '50');
  });

  testWidgets('only a number leaves the amount alone', (tester) async {
    await open(tester, 'Cash In');
    await tester.enterText(tester.formFields.at(1), '15');
    await paste(tester, '0770 000 000');
    expect(tester.fieldText(0), '0770000000');
    expect(tester.fieldText(1), '15');
  });

  testWidgets('two numbers ask, with nothing chosen', (tester) async {
    await open(tester, 'Cash In');
    await paste(tester, '0770000000 or 0780000000, \$20');
    expect(find.text('Check the paste'), findsOneWidget);
    expect(tester.fieldText(0), isEmpty);
    await tester.tap(find.text('0780 000 000'));
    await tester.pumpAndSettle();
    await tester.tapText('Fill in');
    expect(tester.fieldText(0), '0780000000');
    expect(tester.fieldText(1), '20');
  });

  testWidgets('a different value is never replaced without asking', (
    tester,
  ) async {
    await open(tester, 'Cash In');
    await tester.enterText(tester.formFields.at(0), '0780000000');
    await paste(tester, '0770000000');
    expect(find.text('Check the paste'), findsOneWidget);
    expect(tester.fieldText(0), '0780000000');
    await tester.tapText('Cancel');
    expect(tester.fieldText(0), '0780000000');
  });

  testWidgets('an amount over the limit is not filled in', (tester) async {
    await open(tester, 'Cash In');
    await paste(tester, '0770000000 USD 501');
    if (find.text('Fill in').evaluate().isNotEmpty) {
      await tester.tapText('Fill in');
    }
    expect(tester.fieldText(1), isEmpty);
    await paste(tester, 'USD 500');
    expect(tester.fieldText(1), '500');
  });

  testWidgets('Cash Deposit asks who is who', (tester) async {
    await open(tester, 'Cash Deposit');
    await paste(tester, '0770000000 0780000000 \$30');
    expect(find.text('Check the paste'), findsOneWidget);
    expect(tester.fieldText(0), isEmpty);
    expect(tester.fieldText(1), isEmpty);
  });

  testWidgets('Cash Deposit follows clear labels', (tester) async {
    await open(tester, 'Cash Deposit');
    await paste(
      tester,
      'Sender: 0770000000\nRecipient: 0780000000\nAmount: \$30',
    );
    expect(tester.fieldText(0), '0770000000');
    expect(tester.fieldText(1), '0780000000');
    expect(tester.fieldText(2), '30');
  });

  testWidgets('the type changes only when the person agrees', (tester) async {
    await open(tester, 'Agent to Agent');
    await paste(tester, 'cash in 0770000000 \$20');
    expect(find.text('Customer number'), findsNothing);
    await tester.tapText('Cancel');
    expect(find.text('Agent code'), findsWidgets);
    expect(tester.fieldText(0), isEmpty);
  });

  testWidgets('a confirmation offers import instead', (tester) async {
    await open(tester, 'Cash In');
    await paste(tester, cashInSms('25.00', 'CI-DEMO-0001', '376.26'));
    expect(find.text('Already paid?'), findsOneWidget);
    await tester.tapText('Import SMS');
    expect(find.text('Check the details'), findsOneWidget);
    expect(app.ledger.entries, isEmpty, reason: 'saving needs a tap');
  });

  testWidgets('nothing useful, or an empty clipboard, says so', (tester) async {
    await open(tester, 'Cash In');
    await paste(tester, 'hello there');
    expect(find.text('No number or amount found.'), findsOneWidget);
    await paste(tester, '');
    expect(find.text('Nothing to paste.'), findsOneWidget);
  });

  testWidgets('Cash Out cannot fill a Cash In', (tester) async {
    await open(tester, 'Cash In');
    await paste(tester, 'Cash Out USD 25 for 0770000000');
    expect(tester.fieldText(0), isEmpty);
    expect(tester.fieldText(1), isEmpty);
    expect(tester.canDial, isFalse);
  });

  testWidgets('a PIN is never filled in', (tester) async {
    await open(tester, 'Agent to Agent');
    await paste(tester, 'PIN 1234');
    expect(tester.fieldText(0), isEmpty);
    expect(tester.fieldText(1), isEmpty);
  });

  testWidgets('the clipboard is read only on a tap', (tester) async {
    var reads = 0;
    app = TestApp(prefs: {});
    tester.setClipboard(null);
    await tester.pumpApp(app);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method.startsWith('Clipboard.')) reads++;
        return null;
      },
    );
    await tester.tapText('Cash In');
    await tester.enterText(tester.formFields.at(0), sampleNumber);
    await tester.pump(const Duration(minutes: 5));
    await tester.tapText('Activity');
    await tester.tapText('Dial');
    expect(reads, 0);
  });
}
