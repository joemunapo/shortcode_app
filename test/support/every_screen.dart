import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const screenSizes = {
  'small phone': Size(320, 568),
  'phone': Size(360, 800),
  'large phone': Size(390, 844),
  'phone on its side': Size(800, 360),
  'tablet': Size(768, 1024),
  'wide tablet': Size(1280, 800),
  'split screen': Size(1024, 768),
};

/// Opens every screen. A layout overflow fails the test by itself.
Future<void> visitAll(WidgetTester tester) async {
  Future<void> back() async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
  }

  for (final method in ['Cash Deposit', 'Cash In', 'Buy Airtime']) {
    await tester.tapText(method);
    await tester.enterText(find.byType(TextField).last, '99999');
    await tester.pumpAndSettle();
  }
  await tester.tapText('Import SMS');
  await tester.enterText(
    find.byType(TextField).last,
    cashInSms('40.00', 'CI-DEMO-0077', '260.00'),
  );
  await tester.pumpAndSettle();
  await back();
  final strip = find.textContaining('Balance USD', findRichText: true);
  await tester.ensureVisible(strip);
  await tester.pumpAndSettle();
  await tester.tap(strip);
  await tester.pumpAndSettle();
  await tester.tapText('Balance history');
  await back();
  await tester.tapText('Activity');
  final row = find.text('\$75.00');
  await tester.scrollUntilVisible(
    row,
    120,
    scrollable: find
        .descendant(
          of: find.byType(CustomScrollView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  await tester.tapText('Share proof');
  await back();
  await tester.tapText('Day');
  await tester.tapText('Record Cash Out');
  await back();
  await tester.tapText('Movement');
  await back();
  await tester.tapText('Reports');
  await tester.tapText('Fri 25 Dec');
  await back();
  await tester.tapText('Close shift');
  await back();
  await tester.tapText('Settings');
  await tester.tapText('Cash In limit');
  await back();
}

/// Runs [visitAll] on every screen size at one text size.
void testEveryScreen({
  required double textScale,
  required Brightness brightness,
}) {
  for (final MapEntry(key: name, value: size) in screenSizes.entries) {
    testWidgets('$name at ${(textScale * 100).round()}% text', (tester) async {
      final app = TestApp();
      await app.seedDay();
      await tester.pumpApp(
        app,
        size: size,
        textScale: textScale,
        brightness: brightness,
      );
      await visitAll(tester);
    });
  }
}
