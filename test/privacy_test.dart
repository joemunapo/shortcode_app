import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/core/share_document.dart';
import 'package:shortcode/features/day/domain/report_document.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';
import 'package:shortcode/features/ledger/domain/payment_proof.dart';

import 'support/harness.dart';

/// Chunk names of a PNG, in order.
List<String> _chunks(Uint8List png) {
  final data = ByteData.sublistView(png);
  final names = <String>[];
  for (var i = 8; i < png.length;) {
    names.add(ascii.decode(png.sublist(i + 4, i + 8)));
    i += 12 + data.getUint32(i);
  }
  return names;
}

void main() {
  late TestApp app;
  setUp(() async {
    app = TestApp();
    await app.seedDay();
  });

  LedgerEntry paid() => app.byReference('CI-DEMO-0001');

  group('proof of payment', () {
    test('shows exactly these lines', () {
      expect(PaymentProof.of(paid())!.toDocument().text.split('\n'), [
        'Payment record',
        'Cash In',
        'USD 25.00',
        'Recipient: Sample Customer',
        'Date: 26 Dec 2026',
        'Time: 13:36 CAT',
        'Reference: CI-DEMO-0001',
        'Shortcode',
        'GitHub: joemunapo',
      ]);
    });

    test('shows the full recipient name on each proof', () {
      expect(PaymentProof.of(paid())!.name, 'Sample Customer');
    });

    test('never has a balance, commission or number', () {
      final entry = paid();
      expect(entry.walletBalanceMinor, 32000);
      expect(entry.commissionMinor, 10);
      expect(entry.number, sampleNumber);
      final text = PaymentProof.of(entry)!.toDocument().text;
      for (final private in ['320', '0.10', '770000000', '0770', 'alance']) {
        expect(text, isNot(contains(private)));
      }
    });

    test('a message without a known time claims none', () async {
      final sms = await app.import(
        cashInSms('33.00', 'CI-DEMO-0033', '1.00'),
        at(17, 0),
        timeSource: TimeSource.imported,
      );
      await app.ledger.acceptUnmatched(sms.id);
      final text = PaymentProof.of(
        app.ledger.entry(sms.id)!,
      )!.toDocument().text;
      expect(text, contains('Imported: 26 Dec 2026, 17:00 CAT'));
      expect(text, isNot(contains('Time:')));
    });

    test('only a confirmed SMS has one', () async {
      for (final entry in app.ledger.entries) {
        final proof = PaymentProof.of(entry);
        if (entry.status != EntryStatus.confirmed || !entry.hasSms) {
          expect(proof, isNull, reason: '${entry.status}');
        }
      }
      await app.ledger.markDisputed(paid().id);
      expect(PaymentProof.of(paid()), isNull);
    });
  });

  test('the report has no names, numbers or references', () {
    final shift = app.ledger.shifts.first;
    final text = reportDocument(shift.revisions.last).text;
    for (final private in ['Customer:', 'Sample Customer', '0770', 'DEMO']) {
      expect(text, isNot(contains(private)));
    }
    expect(text, contains('Cash In · 1 confirmed: USD 150.00'));
    expect(text, contains(DocBrand.name));
    expect(text, contains('GitHub: joemunapo'));
    expect(text, isNot(contains('by Joe Munapo')));
    expect(text, contains('Commission: USD 0.10'));
    expect(text, contains('Not profit'));
  });

  testWidgets('images are opaque and carry no hidden text', (tester) async {
    await tester.runAsync(() async {
      final png = await PaymentProof.of(paid())!.toDocument().toPng();
      final chunks = _chunks(png).toSet();
      expect(chunks, containsAll(['IHDR', 'IDAT', 'IEND']));
      expect(
        chunks.intersection({'tEXt', 'zTXt', 'iTXt', 'eXIf', 'tIME'}),
        isEmpty,
      );
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      final pixels = (await image.toByteData())!;
      for (var i = 3; i < pixels.lengthInBytes; i += 4) {
        if (pixels.getUint8(i) != 255) fail('A pixel is see-through');
      }
      expect(pixels.getUint32(0), 0xFFFFFFFF);
    });
  });

  testWidgets('sharing uses a neutral file name', (tester) async {
    await tester.pumpApp(app);
    await tester.tapText('Activity');
    await tester.tap(find.text('\$25.00'));
    await tester.pumpAndSettle();
    await tester.tapText('Share proof');
    expect(find.text('Show full name'), findsNothing);
    final preview = tester.widget<ShareDocumentPreview>(
      find.byType(ShareDocumentPreview),
    );
    expect(preview.document.text, contains('Recipient: Sample Customer'));
    expect(app.phone.sharedImages, isEmpty, reason: 'only a tap shares');
    await tester.runAsync(() async {
      await tester.tap(find.text('Share image'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    expect(app.phone.sharedImages.single.name, 'payment-record.png');
  });

  testWidgets('Hide balance hides it everywhere it is listed', (tester) async {
    await tester.pumpApp(app);
    await tester.tapText('Settings');
    await tester.tapText('Hide balance');
    await tester.tapText('Dial');
    expect(find.textContaining('300.00', findRichText: true), findsNothing);
    expect(
      find.textContaining('Balance hidden', findRichText: true),
      findsOneWidget,
    );
    await tester.tapText('Day');
    expect(find.text('Hidden'), findsOneWidget);
    await tester.tapText('Activity');
    await tester.tap(find.text('\$25.00'));
    await tester.pumpAndSettle();
    expect(find.text('USD 320.00'), findsNothing);
    expect(find.text('USD 0.10'), findsNothing);
  });

  testWidgets('App lock closes records but never the dialler', (tester) async {
    app.phone.unlocks = false;
    await app.services.settings.load();
    await app.services.settings.setAppLock(true);
    await tester.pumpApp(app);
    expect(find.textContaining('300.00', findRichText: true), findsNothing);
    await tester.tapText('Cash In');
    await tester.enterText(tester.formFields.at(0), sampleNumber);
    await tester.enterText(tester.formFields.at(1), '5');
    await tester.pumpAndSettle();
    await tester.tapText('Dial EcoCash');
    expect(app.phone.calls, hasLength(1));
    await tester.tapText('Activity');
    expect(find.text('Records are locked'), findsOneWidget);
    await tester.tapText('Unlock');
    expect(find.text('Records are locked'), findsOneWidget);
    app.phone.unlocks = true;
    await tester.tapText('Unlock');
    expect(find.text('Records are locked'), findsNothing);
  });

  testWidgets('returning to a locked app dismisses open transaction sheets', (
    tester,
  ) async {
    await app.services.settings.load();
    await app.services.settings.setAppLock(true);
    app.services.lock.unlockedNow();
    await tester.pumpApp(app);
    await tester.tapText('Activity');
    await tester.tap(find.text('\$25.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tapText('Change drawer cash');
    expect(find.text('Drawer cash'), findsOneWidget);
    final transition = tester.binding.handleAppLifecycleStateChanged;
    transition(AppLifecycleState.inactive);
    transition(AppLifecycleState.hidden);
    transition(AppLifecycleState.paused);
    app.clock.now = app.clock.now.add(const Duration(minutes: 2));
    transition(AppLifecycleState.hidden);
    transition(AppLifecycleState.inactive);
    transition(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Drawer cash'), findsNothing);
    expect(find.text('Records are locked'), findsOneWidget);
  });

  testWidgets('shortening retention requires unlocking records', (
    tester,
  ) async {
    final locked = TestApp(prefs: {'app_lock': true});
    locked.phone.unlocks = false;
    locked.clock.now = DateTime.utc(2026, 5, 1);
    await locked.ledger.recordCashOut(amountMinor: 2000);
    locked.clock.now = at(9, 0);
    await tester.pumpApp(locked);
    await tester.tapText('Settings');
    await tester.tapText('Keep records for');
    await tester.tapText('3 months');
    expect(find.text('Delete older records?'), findsNothing);
    expect(locked.services.settings.keepMonths, 12);
    expect(locked.ledger.entries, hasLength(1));
  });

  testWidgets('a shared SMS cannot reveal locked activity', (tester) async {
    await app.services.settings.load();
    await app.services.settings.setAppLock(true);
    app.phone.sharedText = cashInSms('25.00', 'CI-DEMO-0001', '320.00');
    await tester.pumpApp(app);
    expect(find.text('Already saved'), findsNothing);
    expect(find.text('Records are locked'), findsOneWidget);
    await tester.tapText('Unlock');
    expect(find.text('Already saved'), findsOneWidget);
  });

  testWidgets('Settings opens the published privacy policy', (tester) async {
    await tester.pumpApp(app);
    await tester.tapText('Settings');
    await tester.tapText('Privacy policy');
    expect(app.phone.openedUrls, [
      'https://joemunapo.github.io/shortcode_app/privacy-policy/',
    ]);
  });

  test(
    'Android only requests dialling, SIM choice and read-only SMS access',
    () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final permissions = RegExp(
        r'<uses-permission[^>]*android:name="android\.permission\.(\w+)"',
      ).allMatches(manifest).map((m) => m[1]).toSet();
      expect(permissions, {'CALL_PHONE', 'READ_PHONE_STATE', 'READ_SMS'});
    },
  );

  test('Android offers Shortcode when plain text is shared', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final filters = RegExp(
      r'<intent-filter.*?</intent-filter>',
      dotAll: true,
    ).allMatches(manifest).map((m) => m[0]!);
    expect(
      filters.where(
        (f) =>
            f.contains('android.intent.action.SEND"') &&
            f.contains('android.intent.category.DEFAULT') &&
            f.contains('text/plain'),
      ),
      hasLength(1),
    );
  });

  test('records are kept out of phone backups', () {
    final store = File(
      'android/app/src/main/kotlin/shortcode/fintraqr/com/SecureDocuments.kt',
    ).readAsStringSync();
    expect(store, contains('noBackupFilesDir'));
    expect(store, isNot(contains('context.filesDir')));
  });
}
