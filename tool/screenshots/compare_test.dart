import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/harness.dart';
import 'shots.dart';

/// The screen after each tap, to set beside the old app.
void main() {
  setUpAll(Shots.loadFonts);

  for (final (method, name) in [
    ('Cash In', 'cash-in'),
    ('Cash Deposit', 'cash-deposit'),
  ]) {
    testWidgets(method, (tester) async {
      final app = TestApp();
      await app.seedDay();
      final shots = Shots(tester, 'old-vs-new');
      await shots.open(app);
      await tester.tapText(method);
      await shots.save('$name-1-type');
      await tester.tapText('Sample Customer');
      await shots.save('$name-2-saved');
      await tester.tap(find.byType(TextField).last);
      await tester.enterText(
        find.byType(TextField).last,
        method == 'Cash In' ? '25' : '50',
      );
      shots.keyboard(isOpen: true);
      await tester.pumpAndSettle();
      await shots.save('$name-3-amount');
      expect(find.text('Dial EcoCash').hitTestable(), findsOneWidget);
      shots.keyboard(isOpen: false);
    });
  }
}
