import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/core/platform/sms_inbox.dart';
import 'package:shortcode/features/ledger/data/automatic_import.dart';
import 'package:shortcode/features/ledger/data/ledger_store.dart';
import 'package:shortcode/features/ledger/domain/ledger_entry.dart';
import 'package:shortcode/features/ledger/domain/payment_proof.dart';
import 'package:shortcode/features/settings/app_settings.dart';

import 'support/harness.dart';

class FakeInbox extends SmsInbox {
  bool allowed = true;
  int reads = 0;
  int requests = 0;
  final messages = <InboxMessage>[];
  @override
  Future<bool> permission({bool ask = false}) async {
    if (ask) requests++;
    return allowed;
  }

  @override
  Future<List<InboxMessage>> read(int since, int after) async {
    reads++;
    return messages.where((m) => m.id > after && m.date >= since).toList();
  }

  @override
  Future<void> listen(void Function()? callback) async {}
}

void main() {
  late TestApp app;
  late FakeInbox phone;
  late AutomaticImport sync;
  final body = cashInSms('25.00', 'CI-DEMO-1', '376.26');
  void receive(String text, {String sender = '+263164USD', DateTime? time}) {
    phone.messages.add(
      InboxMessage(
        phone.messages.length + 1,
        (time ?? app.clock.now).millisecondsSinceEpoch,
        sender,
        text,
      ),
    );
  }

  setUp(() async {
    app = TestApp();
    phone = FakeInbox();
    await app.ledger.load();
    sync = AutomaticImport(app.ledger, phone);
  });

  test(
    'new inbound Cash Out needs no dial and can be pasted later without a duplicate',
    () async {
      await sync.enable();
      receive(cashOutSms, sender: 'OTHER');
      receive(cashOutSms.replaceFirst('was successful', 'failed'));
      await sync.refresh();
      expect(app.ledger.entries, isEmpty);
      receive(cashOutSms, time: at(18, 4));
      await sync.refresh();
      final saved = app.ledger.entries.single;
      expect(saved.kind, EntryKind.cashOut);
      expect(saved.source, EntrySource.smsInbox);
      expect(saved.status, EntryStatus.confirmed);
      expect(saved.occurredAt, at(18, 4));
      await app.import(cashOutSms, at(18, 7));
      expect(app.ledger.entries, hasLength(1));
    },
  );

  test(
    'manual reference recorded after SMS arrival is reconciled on reopen',
    () async {
      await sync.enable();
      receive(cashOutSms, time: at(18, 1));
      app.clock.now = at(18, 5);
      await app.ledger.recordCashOut(
        amountMinor: 20000,
        reference: 'CO250101.1200.T0000001',
      );
      await sync.refresh();
      expect(app.ledger.entries.single.status, EntryStatus.confirmed);
      expect(app.ledger.entries.single.source, EntrySource.manual);
    },
  );

  test(
    'a possible manual Cash Out is not automatically counted twice',
    () async {
      await sync.enable();
      receive(cashOutSms, time: at(18, 1));
      app.clock.now = at(18, 5);
      await app.ledger.recordCashOut(amountMinor: 20000);
      await sync.refresh();
      final unmatched = app.ledger.entries.singleWhere(
        (e) => e.status == EntryStatus.unmatched,
      );
      expect(app.ledger.entries.where((e) => e.counts), hasLength(1));
      final manual = app.ledger.candidatesFor(unmatched).single;
      await app.ledger.matchUnmatched(unmatched.id, manual.id);
      expect(app.ledger.entries.single.status, EntryStatus.confirmed);
      expect(app.ledger.entries.single.number, sampleNumber2);
      await app.import(cashOutSms, at(18, 6));
      expect(app.ledger.entries, hasLength(1));
    },
  );

  test('no access without consent or after Android denial', () async {
    receive(body);
    await sync.refresh();
    phone.allowed = false;
    await sync.enable();
    expect(phone.reads, 0);
    expect(sync.enabled, isFalse);
  });

  test('new only, correct sender and known formats, no raw text', () async {
    receive(body, time: at(10, 0));
    await sync.enable();
    receive(body, sender: 'EcoCash');
    receive(body, sender: '+263164USD1');
    receive('Your PIN is 1234');
    receive('Unknown offer');
    await sync.refresh();
    expect(app.ledger.entries, isEmpty);
    receive(body, sender: '+263164USD');
    await sync.refresh();
    expect(app.ledger.entries.single.status, EntryStatus.unmatched);
    expect(app.ledger.entries.single.counts, isFalse);
    expect(app.store.documents.values.join(), isNot(contains(body)));
    receive(body);
    await sync.refresh();
    expect(app.ledger.entries, hasLength(1));
    expect(app.ledger.entries.single.occurredAt, app.clock.now);
  });

  test(
    'one matching dial imports once and the proof shows the full name',
    () async {
      await sync.enable();
      await app.dial(sampleNumber, 25, at(18, 1));
      receive(body, time: at(18, 2));
      await Future.wait([sync.refresh(), sync.refresh()]);
      final entry = app.ledger.entries.single;
      expect(entry.status, EntryStatus.confirmed);
      expect(entry.smsSource, EntrySource.smsInbox);
      final proof = PaymentProof.of(entry)!.toDocument().text;
      expect(proof, contains('Recipient: Sample Customer'));
      expect(proof, isNot(contains('independently verified')));
      expect(proof, contains('GitHub: joemunapo'));
      expect(entry.occurredAt, at(18, 1));
    },
  );

  test('ambiguous messages leave both calls alone', () async {
    await sync.enable();
    await app.dial(sampleNumber, 25, at(18, 2));
    await app.dial(sampleNumber, 25, at(18, 3));
    receive(body, time: at(18, 4));
    await sync.refresh();
    expect(app.ledger.entries.where((e) => e.counts), isEmpty);
    expect(app.ledger.entries, hasLength(3));
  });

  test(
    'switching off prevents further reads and deletes stay deleted',
    () async {
      await sync.enable();
      receive(body);
      await sync.refresh();
      await app.ledger.remove(app.ledger.entries.single.id);
      await sync.refresh();
      expect(app.ledger.entries, isEmpty);
      await sync.disable();
      final reads = phone.reads;
      receive(body);
      await sync.refresh();
      expect(phone.reads, reads);
      expect(sync.enabled, isFalse);
    },
  );

  test(
    'picks up arrivals after a restart and leaves previous SMS alone',
    () async {
      receive(body, time: at(17, 59));
      await sync.enable();
      await app.dial(sampleNumber, 25, at(18, 1));
      sync.dispose();
      receive(body, time: at(18, 2));
      final reopened = LedgerStore(app.store, clock: app.clock.call);
      await reopened.load();
      expect(reopened.entries.single.status, EntryStatus.awaiting);
      final next = AutomaticImport(reopened, phone);
      await next.refresh();
      expect(reopened.entries.single.status, EntryStatus.confirmed);
      expect(reopened.entries.single.reference, 'CI-DEMO-1');
      await next.disable();
      final third = LedgerStore(app.store);
      await third.load();
      expect(third.inboxCursor, isNull);
      expect(third.entries.single.smsSource, EntrySource.smsInbox);
    },
  );

  test('revoked permission disables reads and resets consent', () async {
    await sync.enable();
    phone.allowed = false;
    final count = phone.reads;
    await sync.refresh();
    expect(sync.enabled, isFalse);
    expect(sync.denied, isTrue);
    expect(phone.reads, count);
    phone.allowed = true;
    await sync.refresh();
    expect(phone.reads, count);
  });

  test('an open manual preview cannot duplicate an automatic import', () async {
    await sync.enable();
    final preview = app.ledger.previewSms(body, at: app.clock.now);
    receive(body);
    await sync.refresh();
    await app.ledger.importSms(
      preview,
      source: EntrySource.smsPasted,
      at: app.clock.now,
      timeSource: TimeSource.imported,
    );
    expect(app.ledger.entries, hasLength(1));
    expect(app.ledger.entries.single.smsSource, EntrySource.smsInbox);
  });

  test('conflicting transaction reference stays out of totals', () async {
    await sync.enable();
    await app.dial(sampleNumber, 25, at(18, 1));
    receive(body, time: at(18, 3));
    receive(cashInSms('27.00', 'CI-DEMO-1', '370.00'), time: at(18, 4));
    await sync.refresh();
    expect(app.ledger.entries.where((e) => e.counts), hasLength(1));
    expect(
      app.ledger.entries.where((e) => e.status == EntryStatus.needsReview),
      hasLength(1),
    );
  });

  test('disabled time is not backfilled after turning back on', () async {
    await sync.enable();
    await sync.disable();
    receive(body, time: at(18, 5));
    app.clock.now = at(18, 10);
    await sync.enable();
    expect(app.ledger.entries, isEmpty);
    receive(body, time: at(18, 11));
    await sync.refresh();
    expect(app.ledger.entries, hasLength(1));
  });

  test(
    'message before a later dial can never confirm it automatically',
    () async {
      await sync.enable();
      await app.dial(sampleNumber, 25, at(18, 1));
      receive(body, time: at(18, 0));
      await sync.refresh();
      expect(app.ledger.entries.where((e) => e.counts), isEmpty);
    },
  );

  testWidgets('first launch offers automatic import before opening Settings', (
    tester,
  ) async {
    final inbox = FakeInbox();
    final first = TestApp(inbox: inbox);
    await tester.pumpApp(first);
    expect(find.text('Automatic import'), findsOneWidget);
    expect(find.text('Allow SMS access').hitTestable(), findsOneWidget);
    expect(
      find.text(
        'The Shortcode app reads new EcoCash texts to log payments on your phone.',
      ),
      findsOneWidget,
    );
    expect(find.text('Dial EcoCash'), findsOneWidget);
    expect(inbox.requests, 0);
    expect(inbox.reads, 0);
    await tester.tapText('Allow SMS access');
    expect(inbox.requests, 1);
    expect(first.services.automatic!.enabled, isTrue);
    expect(first.services.settings.showImportSetup, isFalse);
    expect(inbox.reads, 1);
    expect(find.text('Allow SMS access'), findsNothing);
    expect(
      find.textContaining('Automatic import on', findRichText: true),
      findsOneWidget,
    );
    await tester.tapText('Settings');
    await tester.tapText('Automatic import');
    expect(first.services.automatic!.enabled, isFalse);
    await tester.tapText('Dial');
    expect(find.text('Allow SMS access'), findsNothing);
    expect(inbox.requests, 1);
  });

  testWidgets('skip keeps dialling and manual import available after restart', (
    tester,
  ) async {
    final inbox = FakeInbox();
    final first = TestApp(inbox: inbox);
    await tester.pumpApp(first);
    await tester.tapText('Skip');
    expect(find.text('Allow SMS access'), findsNothing);
    expect(find.text('Import SMS'), findsOneWidget);
    expect(find.text('Cash In').hitTestable(), findsOneWidget);
    final settings = AppSettings();
    await settings.load();
    expect(settings.showImportSetup, isFalse);
    expect(inbox.requests, 0);
    expect(inbox.reads, 0);
    await tester.tapText('Settings');
    await tester.tapText('Automatic import');
    expect(inbox.requests, 0);
    await tester.tapText('Allow SMS access');
    expect(inbox.requests, 1);
    expect(first.services.automatic!.enabled, isTrue);
  });

  testWidgets('denying SMS does not read or repeatedly prompt', (tester) async {
    final inbox = FakeInbox()..allowed = false;
    final first = TestApp(inbox: inbox);
    await tester.pumpApp(first);
    await tester.tapText('Allow SMS access');
    expect(find.text('Allow SMS access'), findsNothing);
    expect(first.services.automatic!.enabled, isFalse);
    expect(first.services.settings.showImportSetup, isFalse);
    await first.services.automatic!.refresh();
    expect(inbox.requests, 1);
    expect(inbox.reads, 0);
  });

  testWidgets('existing permissions carry over and catch up without a prompt', (
    tester,
  ) async {
    final inbox = FakeInbox();
    final first = TestApp(inbox: inbox);
    await first.ledger.setInboxCursor((
      since: at(17, 0).millisecondsSinceEpoch,
      after: 5,
    ));
    inbox.messages.add(
      InboxMessage(
        6,
        at(17, 3).millisecondsSinceEpoch,
        SmsInbox.sender,
        cashOutSms,
      ),
    );
    await tester.pumpApp(first);
    expect(find.text('Allow SMS access'), findsNothing);
    expect(inbox.requests, 0);
    expect(first.ledger.entries.single.kind, EntryKind.cashOut);
    expect(first.ledger.entries.single.status, EntryStatus.confirmed);
    expect(first.ledger.inboxCursor!.after, 6);
    expect(first.services.settings.showImportSetup, isFalse);
  });

  testWidgets('automatic import fits a small dialler at large text scale', (
    tester,
  ) async {
    final first = TestApp(inbox: FakeInbox());
    await tester.pumpApp(first, size: const Size(320, 640), textScale: 2);
    expect(find.text('Automatic import'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapText('Skip');
    expect(find.text('Allow SMS access'), findsNothing);
  });
}
