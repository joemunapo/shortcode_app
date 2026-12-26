import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/every_screen.dart';
import 'support/harness.dart';

void main() {
  testEveryScreen(textScale: 1, brightness: Brightness.dark);

  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets('Dial stays above the keyboard at ${size.width}', (
      tester,
    ) async {
      final app = TestApp();
      await tester.pumpApp(app, size: size);
      await tester.tapText('Cash In');
      await tester.tapText('Sample Customer');
      await tester.enterText(find.byType(TextField).last, '25');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      final button = find.widgetWithText(ElevatedButton, 'Dial EcoCash');
      expect(tester.getRect(button).bottom, lessThan(size.height - 260));
      expect(
        tester.getRect(find.byType(TextField).last).bottom,
        lessThan(tester.getRect(button).top),
        reason: 'the amount stays in view',
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(app.phone.calls, hasLength(1));
    });
  }

  testWidgets('nothing scrolls under the clock', (tester) async {
    final app = TestApp();
    await tester.pumpApp(app, size: const Size(320, 568));
    tester.view.padding = const FakeViewPadding(top: 40);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(CustomScrollView)).dy, 40);
  });

  testWidgets('touch targets and labels', (tester) async {
    final handle = tester.ensureSemantics();
    final app = TestApp();
    await app.seedDay();
    await tester.pumpApp(app);
    await tester.tapText('Cash In');
    for (final tab in ['Dial', 'Activity', 'Day', 'Settings']) {
      await tester.tapText(tab);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    handle.dispose();
  });
}
