import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'support/harness.dart';

/// The old app needed these four taps, a scroll to reach the button, and then
/// Call in the phone dialer. Every tap here lands without scrolling.
const _oldTaps = 4;

void main() {
  late TestApp app;
  late int taps;

  Future<void> open(WidgetTester tester) async {
    app = TestApp();
    await app.seedDay();
    taps = 0;
    await tester.pumpApp(app);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    expect(finder.hitTestable(), findsOneWidget);
    await tester.tap(finder);
    await tester.pumpAndSettle();
    taps++;
  }

  testWidgets('the app opens on the dialler, in the old order', (tester) async {
    await open(tester);
    final order = [
      'Agent to Agent',
      'Cash In',
      'Buy Airtime',
      'Cash Deposit',
    ].map((t) => tester.getCenter(find.text(t))).toList();
    expect(order[0].dy, order[1].dy);
    expect(order[2].dy, order[3].dy);
    expect(order[0].dx, lessThan(order[1].dx));
    expect(order[0].dy, lessThan(order[2].dy));
    expect(find.text('Agent code'), findsOneWidget);

    await tester.tapText('Cash Deposit');
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final fields = [
      'Sender number',
      'Recipient number',
      'Saved & recent · hold to edit',
      'USD amount',
      'USSD preview',
      'Dial EcoCash',
    ].map(top).toList();
    expect(fields, [...fields]..sort());
  });

  testWidgets('Cash In takes no more taps than before', (tester) async {
    await open(tester);
    await tap(tester, find.text('Cash In'));
    await tap(tester, find.text('Sample Customer'));
    await tap(tester, find.byType(TextField).last);
    tester.testTextInput.enterText('25');
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Dial EcoCash'));
    expect(app.phone.calls, ['*153*1*1*770000000*25#']);
    expect(taps, lessThanOrEqualTo(_oldTaps));
  });

  testWidgets('Cash Deposit takes no more taps than before', (tester) async {
    await open(tester);
    await tap(tester, find.text('Cash Deposit'));
    expect(tester.fieldText(0), '0770000009', reason: 'last sender');
    await tap(tester, find.text('Sample Customer'));
    await tap(tester, find.byType(TextField).last);
    tester.testTextInput.enterText('50');
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Dial EcoCash'));
    expect(app.phone.calls, ['*153*6*770000009*770000000*50#']);
    expect(taps, lessThanOrEqualTo(_oldTaps));
  });

  testWidgets('the balance is one line until it is opened', (tester) async {
    await open(tester);
    final strip = find.textContaining('Balance USD 300.00', findRichText: true);
    expect(tester.getSize(strip).height, lessThan(24));
    expect(find.text('Balance history'), findsNothing);
    await tester.tap(strip);
    await tester.pumpAndSettle();
    expect(find.text('Balance history'), findsOneWidget);
  });

  testWidgets('the credit is in Settings, not on the dialler', (tester) async {
    await open(tester);
    expect(find.text('Built by Joe Munapo'), findsNothing);
    await tester.tapText('Settings');
    expect(find.text('Built by Joe Munapo'), findsOneWidget);
  });

  for (final (label, icon, url) in [
    ('GitHub', FontAwesomeIcons.github, 'https://github.com/joemunapo'),
    ('X', FontAwesomeIcons.xTwitter, 'https://x.com/joemunapo'),
  ]) {
    testWidgets('the $label logo in Settings opens the right profile', (
      tester,
    ) async {
      await open(tester);
      await tester.tapText('Settings');
      final link = find.byTooltip(label);
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      final logo = find.descendant(of: link, matching: find.byType(FaIcon));
      expect(tester.widget<FaIcon>(logo).icon, icon.data);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(app.phone.openedUrls, [url]);
    });
  }

  testWidgets('amount suggestions are gone', (tester) async {
    await open(tester);
    for (final amount in ['5', '10', '20', '50', '100']) {
      expect(find.text(amount), findsNothing);
      expect(find.text('\$$amount'), findsNothing);
    }
  });
}
