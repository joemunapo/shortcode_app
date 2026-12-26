import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/core/platform/native_phone_service.dart';
import 'package:shortcode/features/day/domain/shift.dart';

import '../../test/support/harness.dart';
import 'shots.dart';

/// Situations rather than screens: pasting, limits, denials and odd messages.
void main() {
  setUpAll(Shots.loadFonts);

  Future<(Shots, TestApp)> start(
    WidgetTester tester, {
    bool hasData = true,
    Size size = const Size(390, 844),
    double textScale = 1,
    void Function(FakePhone phone)? phone,
  }) async {
    final app = TestApp();
    phone?.call(app.phone);
    if (hasData) await app.seedDay();
    final shots = Shots(tester, 'states');
    await shots.open(app, size: size, textScale: textScale);
    return (shots, app);
  }

  Future<void> paste(WidgetTester tester, String text) async {
    tester.setClipboard(text);
    final button = find.byTooltip('Paste').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String amount) async {
    await tester.tapText('Cash In');
    await tester.tapText('Sample Customer');
    await tester.enterText(find.byType(TextField).last, amount);
    await tester.pumpAndSettle();
  }

  testWidgets('dialler', (tester) async {
    final (first, _) = await start(tester, hasData: false);
    await first.save('first-open');
    final (shots, _) = await start(tester);
    await tester.tapText('Cash In');
    await paste(tester, 'Send \$20 to +263 77 000 0000');
    await shots.save('paste-filled');
    await paste(tester, '0770000001 or 0780000000, \$25');
    await shots.save('paste-choose');
    await tester.tapText('Cancel');
    await fill(tester, '501');
    await shots.save('over-limit');
    await fill(tester, '25');
    shots.keyboard(isOpen: true);
    await shots.save('keyboard');
    shots.keyboard(isOpen: false);
  });

  testWidgets('dial problems', (tester) async {
    const sims = [
      DialSim(id: 'a', slot: 0, carrier: 'Network A'),
      DialSim(id: 'b', slot: 1, carrier: 'Network B'),
    ];
    final (denied, _) = await start(
      tester,
      phone: (p) =>
          p.failure = const DialException(DialFailure.permissionDenied),
    );
    await fill(tester, '25');
    await tester.tapText('Dial EcoCash');
    await denied.save('phone-permission-off');
    await tester.tapAt(const Offset(195, 60));
    await tester.pumpAndSettle();

    final (sim, _) = await start(
      tester,
      phone: (p) => p
        ..status = const DialStatus(canCall: true, sims: sims)
        ..failure = const DialException(DialFailure.chooseSim, sims: sims),
    );
    await fill(tester, '25');
    await tester.tapText('Dial EcoCash');
    await sim.save('choose-sim');
    await tester.tapAt(const Offset(195, 60));
    await tester.pumpAndSettle();

    final (tablet, _) = await start(
      tester,
      size: const Size(1280, 800),
      phone: (p) => p.status = const DialStatus(hasPhoneLine: false),
    );
    await tablet.save('tablet-no-sim');
  });

  testWidgets('imports', (tester) async {
    final (shots, app) = await start(tester);
    Future<void> show(String name, String text) async {
      await tester.tapText('Import SMS');
      await tester.enterText(find.byType(TextField).last, text);
      await tester.pumpAndSettle();
      await shots.save(name);
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
    }

    app.clock.now = at(13, 53);
    await show(
      'import-matched',
      cashInSms('40.00', 'CI-DEMO-0010', '280.00', name: 'SAMPLE PERSON'),
    );
    await show(
      'import-duplicate',
      cashInSms('25.00', 'CI-DEMO-0001', '320.00'),
    );
    await show('import-conflict', cashInSms('52.00', 'CI-DEMO-0001', '320.00'));
    await show(
      'import-incomplete',
      'USD 25.00 Cash-In sent to SAMPLE CUSTOMER. COMM: USD 0.10. TXN ID: CI-DEM',
    );
    await show(
      'import-zwg',
      cashInSms('90.00', 'CI-DEMO-0011', '400.00', currency: 'ZWG'),
    );
  });

  testWidgets('report revision', (tester) async {
    final (shots, app) = await start(tester);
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
    await tester.tapText('Day');
    await shots.save('day-closed');
    await tester.tapText('Report');
    await shots.save('report-revision');
  });

  testWidgets('large text and landscape', (tester) async {
    final (large, _) = await start(tester, textScale: 2);
    await large.save('text-200-dial');
    await tester.tapText('Day');
    await large.save('text-200-day');
    final (side, _) = await start(tester, size: const Size(800, 360));
    await fill(tester, '25');
    await side.save('landscape');
  });

  testWidgets('proof image as shared', (tester) async {
    final app = TestApp();
    await app.seedDay();
    await tester.runAsync(() => saveProof(app, 'build/evidence/states'));
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
}
