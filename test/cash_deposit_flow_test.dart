import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortcode/main.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ShortcodeApp());
    await tester.pumpAndSettle();
  }

  testWidgets('cash deposit shows a sender field and builds the new format', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpApp(tester);

    expect(find.text('Sender number'), findsNothing);

    await tester.tap(find.text('Cash Deposit'));
    await tester.pumpAndSettle();

    expect(find.text('Sender number'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '0772123456');
    await tester.enterText(fields.at(1), '0710000000');
    await tester.enterText(fields.at(2), '25');
    await tester.pumpAndSettle();

    expect(find.text('*153*6*772123456*710000000*25#'), findsOneWidget);
  });

  testWidgets('a saved target fills the receiver, not the sender', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'saved_targets_phone':
          '[{"value":"0710000000","name":"Sample Customer","lastUsedAt":1,"useCount":1}]',
    });
    await pumpApp(tester);

    await tester.tap(find.text('Cash Deposit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sample Customer'));
    await tester.pumpAndSettle();

    final senderField = tester.widget<TextField>(find.byType(TextField).at(0));
    final receiverField = tester.widget<TextField>(
      find.byType(TextField).at(1),
    );
    expect(senderField.controller?.text, isEmpty);
    expect(receiverField.controller?.text, '0710000000');

    // Without a sender the code must stay on the base code, never the old
    // *153*6*receiver*amount# format.
    await tester.enterText(find.byType(TextField).at(2), '25');
    await tester.pumpAndSettle();
    expect(find.text('*153*6#'), findsOneWidget);
    expect(find.text('*153*6*710000000*25#'), findsNothing);
  });

  testWidgets('last-used sender is remembered when reopening cash deposit', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'cash_deposit_last_sender': '0772123456',
    });
    await pumpApp(tester);

    await tester.tap(find.text('Cash Deposit'));
    await tester.pumpAndSettle();

    final senderField = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(senderField.controller?.text, '0772123456');
  });
}
