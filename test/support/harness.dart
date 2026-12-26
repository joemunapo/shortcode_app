import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortcode/core/app_scope.dart';
import 'package:shortcode/core/harare_time.dart';
import 'package:shortcode/core/money.dart';
import 'package:shortcode/core/platform/native_phone_service.dart';
import 'package:shortcode/core/platform/secure_store.dart';
import 'package:shortcode/core/platform/sms_inbox.dart';
import 'package:shortcode/features/day/domain/shift.dart';
import 'package:shortcode/features/ledger/data/ledger_store.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';
import 'package:shortcode/features/settings/app_settings.dart';
import 'package:shortcode/main.dart';

// Every name, number, reference and amount here is made up.
const sampleNumber = '0770000000';
const sampleNumber2 = '0770000001';

const savedTargets = {
  'saved_targets_phone':
      '[{"value":"0770000000","name":"Sample Customer","lastUsedAt":3,"useCount":3},'
      '{"value":"0780000000","name":"","lastUsedAt":2,"useCount":1}]',
  'saved_targets_agent':
      '[{"value":"01234","name":"Uptown Agent","lastUsedAt":3,"useCount":3}]',
  'cash_deposit_last_sender': '0770000009',
};

String cashInSms(
  String amount,
  String reference,
  String balance, {
  String name = 'SAMPLE CUSTOMER',
  String commission = '0.10',
  String currency = 'USD',
}) =>
    '$currency $amount Cash-In sent to $name. COMM: $currency $commission. '
    'TXN ID: $reference. New balance: $currency $balance';

// Fictional Cash Out using the carrier's confirmation wording.
const cashOutSms =
    'Ecocash CashOut Confirmation: USD 200.00 transferred from 770000001 - '
    'SAMPLE CUSTOMER was successful. Txn ID: CO250101.1200.T0000001. '
    'New wallet balance: USD 1,109.26.';

String transferSms(String amount, String reference, String balance) =>
    'Transfer Confirmation. USD $amount from 00001-SAMPLE SUPPLIER. '
    'Approval Code: $reference. New Wallet Balance: USD $balance';

/// A Harare wall-clock time on 26 December 2026.
DateTime at(int hour, int minute, {int day = 26}) =>
    fromHarare(2026, 12, day, hour, minute);

class TestClock {
  DateTime now = at(18, 0);

  DateTime call() => now;
}

/// Records what the app asked the phone to do. Nothing is ever dialled.
class FakePhone extends NativePhoneService {
  DialStatus status = const DialStatus(canCall: true);
  DialException? failure;

  /// Set to keep a call from finishing.
  Future<void>? hold;
  final calls = <String>[];
  final simIds = <String?>[];
  final openedInDialer = <String>[];
  final sharedImages = <({Uint8List png, String name, String title})>[];
  final openedUrls = <String>[];
  int settingsOpened = 0;
  bool unlocks = true;
  String? contact;
  String? sharedText;
  void Function()? sharedListener;

  @override
  Future<DialStatus> dialStatus() async => status;

  @override
  Future<void> placeCall(String code, {String? simId}) async {
    calls.add(code);
    simIds.add(simId);
    await hold;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> openDialer(String code) async => openedInDialer.add(code);

  @override
  Future<void> openUrl(String url) async => openedUrls.add(url);

  @override
  Future<void> openAppSettings() async => settingsOpened++;

  @override
  Future<String?> pickContactPhone() async => contact;

  @override
  Future<void> shareImage(
    Uint8List png, {
    required String name,
    required String title,
  }) async => sharedImages.add((png: png, name: name, title: title));

  @override
  Future<bool> saveImage(Uint8List png, {required String name}) async => true;

  @override
  Future<String?> takeSharedText() async {
    final text = sharedText;
    sharedText = null;
    return text;
  }

  @override
  void onSharedText(void Function()? listener) => sharedListener = listener;

  @override
  Future<bool> unlock() async => unlocks;
}

class TestApp {
  TestApp({
    Map<String, Object> prefs = savedTargets,
    MemorySecureStore? store,
    SmsInbox? inbox,
  }) : store = store ?? MemorySecureStore() {
    SharedPreferences.setMockInitialValues(prefs);
    services = AppServices(
      settings: AppSettings(),
      ledger: LedgerStore(this.store, clock: clock.call),
      phone: phone,
      inbox: inbox,
    );
  }

  final clock = TestClock();
  final phone = FakePhone();
  final MemorySecureStore store;
  late final AppServices services;

  LedgerStore get ledger => services.ledger;

  Future<LedgerEntry> import(
    String text,
    DateTime time, {
    String? matchId,
    TimeSource timeSource = TimeSource.entered,
  }) async {
    final preview = ledger.previewSms(
      text,
      at: time,
      nameFor: (n) => n == sampleNumber ? 'Sample Customer' : null,
    );
    return (await ledger.importSms(
      preview,
      source: EntrySource.smsPasted,
      at: time,
      timeSource: timeSource,
      matchId: matchId ?? preview.candidates.singleOrNull?.id,
    ))!;
  }

  Future<LedgerEntry> dial(String number, int usd, DateTime time) {
    clock.now = time;
    return ledger.recordAttempt(
      kind: EntryKind.cashIn,
      amountMinor: usd * 100,
      number: number,
    );
  }

  /// One closed day and one open shift with something to review.
  Future<void> seedDay() async {
    await ledger.load();
    clock.now = at(8, 0, day: 25);
    await import(transferSms('400.00', 'MP-DEMO-0100', '400.00'), clock.now);
    await ledger.startShift(
      shop: 'Sample Shop',
      cashier: 'S.C.',
      openingCash: 10000,
      openingWallet: WalletReading(40000, BalanceSource.lastSms, clock.now),
    );
    clock.now = at(11, 0, day: 25);
    await dial(sampleNumber, 150, at(10, 58, day: 25));
    await import(cashInSms('150.00', 'CI-DEMO-0100', '250.00'), clock.now);
    clock.now = at(15, 0, day: 25);
    await ledger.recordCashOut(amountMinor: 9000);
    clock.now = at(17, 30, day: 25);
    await ledger.closeShift(
      countedCash: 16000,
      closingWallet: WalletReading(34000, BalanceSource.checked, clock.now),
      note: '',
    );

    clock.now = at(7, 55);
    await import(transferSms('160.00', 'MP-DEMO-0001', '500.00'), clock.now);
    clock.now = at(7, 58);
    await ledger.startShift(
      shop: 'Sample Shop',
      cashier: 'S.C.',
      openingCash: 12000,
      openingWallet: WalletReading(50000, BalanceSource.lastSms, at(7, 55)),
    );
    clock.now = at(9, 30);
    await ledger.recordCashOut(amountMinor: 5000);
    await dial(sampleNumber2, 100, at(10, 4));
    await import(
      cashInSms('100.00', 'CI-DEMO-0002', '450.00', name: 'SAMPLE PERSON'),
      at(10, 5),
    );
    clock.now = at(11, 20);
    await ledger.recordCashOut(amountMinor: 7000);
    await dial(sampleNumber, 100, at(11, 41));
    await import(
      cashInSms('100.00', 'CI-DEMO-0003', '420.00', commission: '0.25'),
      at(11, 42),
    );
    await dial(sampleNumber2, 75, at(12, 29));
    await import(
      cashInSms('75.00', 'CI-DEMO-0004', '345.00', name: 'SAMPLE PERSON'),
      at(12, 30),
    );
    await dial(sampleNumber, 25, at(13, 36));
    await import(cashInSms('25.00', 'CI-DEMO-0001', '320.00'), at(13, 37));
    await dial(sampleNumber2, 40, at(13, 52));
    clock.now = at(15, 12);
    await import(
      cashInSms('20.00', 'CI-DEMO-0009', '300.00', name: 'SAMPLE VISITOR'),
      clock.now,
    );
    clock.now = at(16, 40);
    await ledger.recordCashOut(amountMinor: 6000, reference: 'CO-DEMO-0007');
    clock.now = at(18, 0);
  }

  LedgerEntry byReference(String reference) => ledger.entries.singleWhere(
    (e) => e.reference == reference && e.currency == Currency.usd,
  );
}

extension PumpApp on WidgetTester {
  Future<void> pumpApp(
    TestApp app, {
    Size size = const Size(390, 844),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    platformDispatcher
      ..textScaleFactorTestValue = textScale
      ..platformBrightnessTestValue = brightness;
    addTearDown(view.reset);
    addTearDown(platformDispatcher.clearAllTestValues);
    await pumpWidget(ShortcodeApp(services: app.services));
    await pumpAndSettle();
  }

  void setClipboard(String? text) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' && text != null
          ? {'text': text}
          : null,
    );
  }

  Future<void> tapText(String text) async {
    final finder = find.text(text).last;
    await ensureVisible(finder);
    await pumpAndSettle();
    await tap(finder);
    await pumpAndSettle();
  }

  /// The number and amount boxes, whichever type is chosen.
  Finder get formFields => find.byType(TextField);

  String fieldText(int index) =>
      widget<TextField>(formFields.at(index)).controller!.text;

  bool get canDial =>
      widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Dial EcoCash'),
      ).onPressed !=
      null;
}
