import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/features/day/domain/report_document.dart';
import 'package:shortcode/features/ledger/domain/payment_proof.dart';
import 'package:shortcode/features/ledger/presentation/receipt_page.dart';
import 'package:shortcode/features/ledger/presentation/transaction_page.dart';
import 'package:shortcode/main.dart';

import '../../test/support/fonts.dart';
import '../../test/support/harness.dart';

void pushTransaction(NavigatorState nav, String id) =>
    nav.push(MaterialPageRoute<void>(builder: (_) => TransactionPage(id: id)));

void pushReceipt(NavigatorState nav, String id) =>
    nav.push(MaterialPageRoute<void>(builder: (_) => ReceiptPage(id: id)));

/// The two image files other people receive.
Future<void> saveProof(TestApp app, String folder) async {
  final proof = PaymentProof.of(app.byReference('CI-DEMO-0001'))!;
  final report = app.ledger.shifts.first.revisions.last;
  for (final (name, document) in [
    ('shared-proof', proof.toDocument()),
    ('shared-report', reportDocument(report)),
  ]) {
    File('$folder/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(await document.toPng());
  }
}

/// Writes PNGs of the real screens, with made-up data, to build/evidence.
///
///     flutter test tool/screenshots
class Shots {
  Shots(this.tester, this.folder);

  final WidgetTester tester;
  final String folder;
  final _key = GlobalKey();

  static Future<void> loadFonts() {
    EditableText.debugDeterministicCursor = true;
    return loadAppFonts();
  }

  Future<void> open(
    TestApp app, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool hasInsets = true,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = hasInsets
          ? const FakeViewPadding(top: 28, bottom: 18)
          : FakeViewPadding.zero;
    tester.platformDispatcher
      ..platformBrightnessTestValue = brightness
      ..textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: ShortcodeApp(key: UniqueKey(), services: app.services),
      ),
    );
    await tester.pumpAndSettle();
  }

  void keyboard({required bool isOpen}) {
    tester.view
      ..viewInsets = isOpen
          ? const FakeViewPadding(bottom: 290)
          : FakeViewPadding.zero
      ..padding = FakeViewPadding(top: 28, bottom: isOpen ? 0 : 18);
  }

  Future<void> save(String name) async {
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('build/evidence/$folder/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// The screens of one form factor, in one brightness.
  Future<void> tour({
    required Size size,
    required Brightness brightness,
    bool isFull = true,
  }) async {
    final app = TestApp();
    await app.seedDay();
    await open(app, size: size, brightness: brightness);
    await save('01-dial');
    await tester.tapText('Cash In');
    await tester.tapText('Sample Customer');
    await tester.enterText(find.byType(TextField).last, '25');
    await save('02-cash-in');
    await tester.tapText('Cash Deposit');
    await tester.enterText(find.byType(TextField).at(1), sampleNumber);
    await tester.enterText(find.byType(TextField).last, '50');
    await save('03-cash-deposit');
    await tester.tapText('Activity');
    await save('04-activity');
    await tester.tapText('Day');
    await save('05-day');
    await tester.tapText('Settings');
    await save('06-settings');
    if (!isFull) return;

    Future<void> page(String name, VoidCallback go) async {
      go();
      await tester.pumpAndSettle();
      await save(name);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
    }

    await tester.tapText('Dial');
    final strip = find.textContaining('Balance USD', findRichText: true);
    await tester.ensureVisible(strip);
    await tester.pumpAndSettle();
    await tester.tap(strip);
    await save('07-balance-open');
    await tester.tapText('Balance history');
    await page('08-balance-history', () {});
    final paid = app.byReference('CI-DEMO-0001');
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    await page('09-transaction', () => pushTransaction(nav, paid.id));
    await page('10-proof', () => pushReceipt(nav, paid.id));
    final waiting = app.ledger.entries.firstWhere(
      (e) => e.status.name == 'awaiting',
    );
    await page('11-waiting', () => pushTransaction(nav, waiting.id));
    await tester.tapText('Day');
    await tester.tapText('Record Cash Out');
    await tester.enterText(find.byType(TextField).first, '20');
    await page('12-cash-out', () {});
    await tester.tapText('Movement');
    await tester.enterText(find.byType(TextField).first, '500');
    await page('13-movement', () {});
    await tester.tapText('Close shift');
    await tester.enterText(find.byType(TextField).at(0), '220');
    await tester.enterText(find.byType(TextField).at(1), '400.00');
    await tester.pumpAndSettle();
    await save('14-close-shift');
    final close = find.widgetWithText(ElevatedButton, 'Close shift');
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await save('15-report');
  }
}
