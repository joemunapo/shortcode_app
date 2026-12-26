import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/features/shortcode/domain/shortcode_builder.dart';
import 'package:shortcode/features/shortcode/domain/shortcode_method.dart';
import 'package:shortcode/features/shortcode/domain/smart_paste_parser.dart';
import 'package:shortcode/features/shortcode/domain/smart_paste_plan.dart';

const cashIn = ShortcodeMethod.cashIn;
const agent = ShortcodeMethod.agentToAgent;
const airtime = ShortcodeMethod.airtime;
const deposit = ShortcodeMethod.cashDeposit;

PasteReading read(String text, [ShortcodeMethod method = cashIn]) =>
    const SmartPasteParser().read(text, method);

SmartPastePlan plan(
  String text, {
  ShortcodeMethod method = cashIn,
  PasteRole into = PasteRole.recipient,
  String sender = '',
  String target = '',
  String amount = '',
  int max = 500,
}) => SmartPastePlan.from(
  read(text, method),
  method: method,
  pasteInto: into,
  currentSender: sender,
  currentTarget: target,
  currentAmount: amount,
  cashInMaxUsd: max,
);

List<String> phones(String text, [ShortcodeMethod method = cashIn]) => [
  for (final p in read(text, method).phones) p.value,
];

void main() {
  group('examples from the brief', () {
    test('cash in with words', () {
      final p = plan('Cash in USD 75 to 0770 000 000');
      expect(p.needsReview, isFalse);
      expect(p.target.settled, '0770000000');
      expect(p.amount.settled, 75);
      expect(p.notes, isEmpty);
    });

    test('a sender cannot fill a recipient-only form', () {
      for (final method in [cashIn, airtime]) {
        final p = plan('From 0770000001 USD 50', method: method);
        expect(p.foundNothing, isTrue);
        expect(
          plan(
            'From 0770000001 to 0780000002 USD 50',
            method: method,
          ).target.settled,
          '0780000002',
        );
      }
    });

    test('international number and dollar sign', () {
      final p = plan('+263 770 000 000 \$150');
      expect(p.target.settled, '0770000000');
      expect(p.amount.settled, 150);
    });

    test('agent code keeps its leading zeros', () {
      final p = plan('Send agent 007315 \$250', method: agent);
      expect(p.needsReview, isFalse);
      expect(p.target.settled, '007315');
      expect(p.amount.settled, 250);
    });
  });

  group('phone numbers', () {
    for (final text in [
      '0770000000',
      '0770 000 000',
      '0770-000-000',
      '077 000 0000',
      '077-0000000',
      '770000000',
      '770 000 000',
      '263770000000',
      '263 770 000 000',
      '+263770000000',
      '+263 770 000 000',
      '+263-770-000-000',
      '+263 77 000 0000',
      '+263 77 000 0000.',
      '(0770 000 000)',
      '\u202A+263\u00A0770\u00A0000\u00A0000\u202C',
      '+263 770\u2011000\u2011000',
    ]) {
      test('reads ${text.runes.length} chars: $text', () {
        final reading = read(text);
        expect(reading.phones.map((p) => p.value), ['0770000000']);
        expect(reading.amounts, isEmpty);
        expect(reading.issues, isEmpty);
      });
    }

    test('078 is Econet, 071 and 073 are questioned, not refused', () {
      expect(plan('0780 000 000').target.settled, '0780000000');
      for (final other in ['0710000000', '0730000000']) {
        final p = plan(other);
        expect(p.target.options, [other]);
        expect(p.target.settled, isNull);
        expect(p.needsReview, isTrue);
        expect(p.notes.single, contains('Econet'));
      }
    });

    for (final text in [
      '0770 000 00',
      '+263 770 000 00',
      '077000000012',
      '0770 000 00 5',
      '+2630770000000',
      '07700000',
    ]) {
      test('refuses the malformed number $text', () {
        final reading = read(text);
        expect(reading.phones, isEmpty);
        expect(reading.amounts, isEmpty);
        expect(reading.issues, contains(PasteIssue.malformedNumber));
        expect(plan(text).foundNothing, isTrue);
      });
    }

    test('a malformed number does not swallow a clear amount', () {
      final p = plan('0770 000 00 USD 75');
      expect(p.target.isEmpty, isTrue);
      expect(p.amount.settled, 75);
      expect(p.notes.single, contains('incomplete'));
    });

    test('the same number twice is one number', () {
      expect(phones('0770000000 or +263 770 000 000'), ['0770000000']);
    });

    test('several numbers need a choice', () {
      final p = plan('USD 20 to 0770000001 or 0770000002');
      expect(p.target.options, ['0770000001', '0770000002']);
      expect(p.target.settled, isNull);
      expect(p.needsReview, isTrue);
      expect(p.amount.settled, 20);
    });
  });

  group('amounts', () {
    void amounts(
      String text,
      List<int> expected, [
      Set<PasteIssue> issues = const {},
    ]) {
      test('"$text" gives $expected', () {
        final reading = read(text);
        expect(reading.amounts, expected);
        expect(reading.issues, issues);
      });
    }

    amounts('USD 75', [75]);
    amounts('usd75', [75]);
    amounts('75 USD', [75]);
    amounts('75usd', [75]);
    amounts('US\$75', [75]);
    amounts('\$75', [75]);
    amounts('75\$', [75]);
    amounts('75 dollars', [75]);
    amounts('USD: 75', [75]);
    amounts('\$75.00', [75]);
    amounts('Pay \$75. Thanks', [75]);
    amounts('USD 1,250', [1250]);
    amounts('\$20 yes \$20', [20]);
    amounts('\$20 yes \$30', [20, 30]);
    amounts('cash in 75 to 0770000000', [75]);
    amounts('75 to 0770000000', [75]);
    amounts('0770000000 75', [75]);
    amounts('0770000000\n75', [75]);
    amounts('0770000000 - 75.', [75]);

    amounts('USD 75.50', [], {PasteIssue.fractionalAmount});
    amounts('\$75.5', [], {PasteIssue.fractionalAmount});
    amounts('\$499.99', [], {PasteIssue.fractionalAmount});
    amounts('0770000000 75.50', [], {PasteIssue.fractionalAmount});

    amounts('ZWG 75', [], {PasteIssue.nonUsdAmount});
    amounts('ZiG75', [], {PasteIssue.nonUsdAmount});
    amounts('75 ZWG', [], {PasteIssue.nonUsdAmount});
    amounts('ZW\$75', [], {PasteIssue.nonUsdAmount});
    amounts('\$75 ZWG', [], {PasteIssue.nonUsdAmount});
    amounts('R75', [], {PasteIssue.nonUsdAmount});
    amounts('R 75 rand', [], {PasteIssue.nonUsdAmount});
    amounts('A\$75', [], {PasteIssue.nonUsdAmount});
    amounts('£75', [], {PasteIssue.nonUsdAmount});
    amounts('75 euros', [], {PasteIssue.nonUsdAmount});

    amounts('\$75k', [], {PasteIssue.unclearAmount});
    amounts('\$1 000', [], {PasteIssue.unclearAmount});
    amounts('\$75-100', [], {PasteIssue.unclearAmount});
    amounts('\$75 or 80', [], {PasteIssue.unclearAmount});
    amounts('\$20 x 3', [], {PasteIssue.unclearAmount});
    amounts('\$20/50', [], {PasteIssue.unclearAmount});
    amounts('-\$75', [], {PasteIssue.unclearAmount});
    amounts('\$0', [], {PasteIssue.unclearAmount});
    amounts('\$075', [], {PasteIssue.unclearAmount});
    amounts('USD 75,50', [], {PasteIssue.unclearAmount});
    amounts('USD 1.250', [], {PasteIssue.fractionalAmount});
    amounts('USD 1,25,000', [], {PasteIssue.unclearAmount});
    amounts('USD 9999999', [], {PasteIssue.unclearAmount});

    test('dates, times and references are never amounts', () {
      for (final noise in [
        '26/12/2026',
        '26-12-26',
        '2026-12-26',
        '26 Dec 2026',
        'Dec 26',
        '26th December',
        '13:37',
        '1:30 pm',
        '2pm',
        'TXN ID:CI-DEMO-0001',
        'Ref 4455',
        'Approval Code: PP-DEMO-0002',
        'MP261226.1337.H00001',
        'ID 63-123456 X 07',
        '12 Main Street',
      ]) {
        final reading = read('0770000000 $noise');
        expect(reading.phones.single.value, '0770000000', reason: noise);
        expect(reading.amounts, isEmpty, reason: noise);
        final paid = read('$noise USD 40 to 0770000000');
        expect(paid.amounts, [40], reason: noise);
        expect(paid.phones.single.value, '0770000000', reason: noise);
      }
    });

    test('commission, fees and balances are never amounts', () {
      for (final noise in [
        'COMM: USD 0.10',
        'commission is \$2',
        'fee \$1',
        'charges USD 3',
        'New balance: USD 376',
        'balance is now 376',
        '\$376 balance',
        'Commission Balance USD 50.26',
      ]) {
        final reading = read('Cash in USD 40 to 0770000000. $noise');
        expect(reading.amounts, [40], reason: noise);
        expect(reading.issues, isEmpty, reason: noise);
      }
    });

    test('a PIN or OTP is never read', () {
      for (final secret in [
        'PIN 1234',
        'my pin is 1234',
        'OTP: 445566',
        'Your verification code is 445566.',
        '445566 is your OTP',
        'One-time code 445566',
        'Your login code 445566',
        'Your pass code is 445566.',
        'Use 445566 to verify your phone number.',
        'Your EcoCash code is 445566. Do not share this code.',
      ]) {
        final cash = read('0770000000 $secret');
        expect(cash.amounts, isEmpty, reason: secret);
        final toAgent = read('$secret \$20', agent);
        expect(toAgent.agentCodes, isEmpty, reason: secret);
        expect(toAgent.amounts, [20], reason: secret);
      }
    });

    test(
      'a valid amount next to an unusable one is confirmed, not guessed',
      () {
        for (final text in [
          'USD 75 (ZWG 2,000)',
          'USD 75 or was it USD 80.50',
        ]) {
          final p = plan('$text to 0770000000');
          expect(p.amount.options, [75], reason: text);
          expect(p.amount.settled, isNull, reason: text);
          expect(p.needsReview, isTrue, reason: text);
        }
      },
    );
  });

  group('Cash In limit', () {
    test('500 is allowed, 501 is not', () {
      expect(plan('0770000000 \$500').amount.settled, 500);

      final over = plan('0770000000 \$501');
      expect(over.target.settled, '0770000000');
      expect(over.amount.isEmpty, isTrue);
      expect(over.notes.single, contains('USD 501 is above'));
    });

    test('follows the configured limit', () {
      expect(plan('0770000000 \$501', max: 1000).amount.settled, 501);
      expect(plan('0770000000 \$51', max: 50).amount.isEmpty, isTrue);
    });

    test('an over-limit option stays visible but blocked', () {
      final p = plan('0770000000 \$20 yes \$900');
      expect(p.amount.options, [20, 900]);
      expect(p.amount.blocked, {900});
      expect(p.amount.settled, isNull);
    });

    test('no other method inherits it', () {
      expect(plan('agent 007315 \$2500', method: agent).amount.settled, 2500);
      expect(plan('0770000000 \$900', method: airtime).amount.settled, 900);
      expect(plan('0770000000 \$900', method: deposit).amount.settled, 900);
    });

    test('the builder enforces the same boundary for typed amounts', () {
      const builder = ShortcodeBuilder();
      ShortcodeBuildResult build(ShortcodeMethod m, String amount, int max) =>
          builder.build(
            method: m,
            rawTarget: m.needsAgentCode ? '007315' : '0770000000',
            rawSender: '0780000000',
            rawAmount: amount,
            cashInMaxUsd: max,
          );
      expect(build(cashIn, '500', 500).code, '*153*1*1*770000000*500#');
      expect(build(cashIn, '501', 500).isValid, isFalse);
      expect(build(cashIn, '501', 500).code, cashIn.baseCode);
      expect(build(cashIn, '501', 500).error, contains('USD 500'));
      expect(build(cashIn, '501', 501).isValid, isTrue);
      expect(build(agent, '5000', 500).code, '*153*3*007315*5000#');
      expect(build(airtime, '501', 500).isValid, isTrue);
      expect(build(deposit, '501', 500).isValid, isTrue);
    });
  });

  group('agent codes', () {
    void codes(String text, List<String> expected, [List<int>? amounts]) {
      test('"$text" gives $expected', () {
        final reading = read(text, agent);
        expect(reading.agentCodes, expected);
        if (amounts != null) expect(reading.amounts, amounts);
      });
    }

    codes('007315', ['007315'], []);
    codes('007315 250', ['007315'], [250]);
    codes('agent code: 0042 \$30', ['0042'], [30]);
    codes('Agent no 12345, USD 100', ['12345'], [100]);
    codes('send 5000 to 12345', ['12345'], [5000]);
    codes('agent to agent 5000 to 007315', ['007315'], [5000]);
    codes('250 to agent 007315', ['007315'], [250]);
    codes('12345 or 67890', ['12345', '67890']);
    codes('USD 5000', [], [5000]);
    codes('26/12/2026 agent 12345', ['12345'], []);
    codes('0770 000 00', []);

    test('seven digits are left out with a reason', () {
      final p = plan('agent 1234567 \$20', method: agent);
      expect(p.target.isEmpty, isTrue);
      expect(p.amount.settled, 20);
      expect(p.notes.single, contains('4 to 6 digits'));
    });

    test('several agents need a choice', () {
      final p = plan('agent 12345 or agent 67890 \$20', method: agent);
      expect(p.target.options, ['12345', '67890']);
      expect(p.needsReview, isTrue);
    });
  });

  group('Cash Deposit roles', () {
    test('clear labels are mapped', () {
      for (final text in [
        'from 0770000001 to 0780000002 \$50',
        'To: 0780000002 From: 0770000001 \$50',
        'Sender 0770000001, recipient 0780000002, USD 50',
        'Deposit \$50 from Sample One 0770000001 to Sample Two 0780000002',
        '0770000001 (sender) 0780000002 (recipient) \$50',
        'Sender number: +263 770 000 001\nReceiver number: 0780 000 002\n50 USD',
      ]) {
        final p = plan(text, method: deposit);
        expect(p.sender.settled, '0770000001', reason: text);
        expect(p.target.settled, '0780000002', reason: text);
        expect(p.amount.settled, 50, reason: text);
        expect(p.needsReview, isFalse, reason: text);
      }
    });

    test('unclear roles are never guessed', () {
      for (final text in [
        '0770000001 0780000002 \$50',
        'from 0770000001, 0780000002 \$50',
        '0770000001 to 0780000002 \$50',
        'to 0770000001 and to 0780000002 \$50',
        'sender to 0770000001 0780000002',
        'from 0770000001 to 0780000002 or 0780000003',
      ]) {
        final p = plan(text, method: deposit);
        expect(p.sender.isEmpty, isTrue, reason: text);
        expect(p.target.isEmpty, isTrue, reason: text);
        expect(p.unassigned.length, greaterThan(1), reason: text);
        expect(p.needsReview, isTrue, reason: text);
      }
    });

    test('one unlabelled number goes where Paste was tapped', () {
      final to = plan('0770000001', method: deposit);
      expect(to.target.settled, '0770000001');
      expect(to.sender.isEmpty, isTrue);
      final from = plan('0770000001', method: deposit, into: PasteRole.sender);
      expect(from.sender.settled, '0770000001');
      expect(from.target.isEmpty, isTrue);
    });

    test('one labelled number follows its label', () {
      final p = plan('from 0770000001', method: deposit);
      expect(p.sender.settled, '0770000001');
      expect(p.target.isEmpty, isTrue);
    });
  });

  group('existing values and transaction type', () {
    test('a different value is never replaced silently', () {
      final p = plan('0770000002 \$30', target: '0770 000 001', amount: '20');
      expect(p.target.current, '0770000001');
      expect(p.amount.current, 20);
      expect(p.target.settled, isNull);
      expect(p.amount.settled, isNull);
      expect(p.needsReview, isTrue);
    });

    test('the same value written another way is not a conflict', () {
      final p = plan(
        '+263 770 000 001 \$20',
        target: '0770 000 001',
        amount: '20',
      );
      expect(p.needsReview, isFalse);
    });

    test('a remembered deposit sender is not replaced silently', () {
      final p = plan(
        'from 0770000001 to 0780000002',
        method: deposit,
        sender: '0770000009',
      );
      expect(p.sender.current, '0770000009');
      expect(p.needsReview, isTrue);
    });

    test('another transaction type is offered, never taken', () {
      final cash = plan('Cash in USD 75 to 0770000000', method: agent);
      expect(cash.switchTo, [cashIn]);
      expect(cash.target.isEmpty && cash.amount.isEmpty, isTrue);

      expect(plan('Send agent 007315 \$250').switchTo, [agent]);
      expect(plan('airtime \$5 0770000000').switchTo, [airtime]);
      expect(plan('0770000000 \$20', method: agent).switchTo, [
        cashIn,
        airtime,
      ]);
    });

    test('only the recognized field is filled', () {
      final number = plan('call 0770000000');
      expect(number.target.settled, '0770000000');
      expect(number.amount.isEmpty, isTrue);
      final money = plan('USD 75 please');
      expect(money.target.isEmpty, isTrue);
      expect(money.amount.settled, 75);
    });
  });

  group('confirmations and junk', () {
    test('an EcoCash confirmation is flagged so it is not paid twice', () {
      final p = plan(
        'USD 25.00 Cash-In sent to SAMPLE CUSTOMER. COMM: USD 0.10. '
        'TXN ID:CI-DEMO-0001. New balance: USD 376.26',
      );
      expect(p.looksLikeConfirmation, isTrue);
      expect(p.needsReview, isTrue);
      expect(p.amount.options, [25]);
      expect(p.target.isEmpty, isTrue);
    });

    test('unrelated or empty text finds nothing', () {
      for (final text in [
        '',
        '   ',
        'hello there',
        '😀😀',
        '*153*1*1*770000000*25#',
        '1234567890',
        'USD',
        '\$',
        '+263',
        '....,,,,',
      ]) {
        for (final method in ShortcodeMethod.values) {
          final p = plan(text, method: method);
          expect(p.foundNothing, isTrue, reason: '$text / $method');
        }
      }
    });

    test('very long text is refused, and fast', () {
      final watch = Stopwatch()..start();
      final p = plan('0770000000 ' * 5000);
      expect(p.foundNothing, isTrue);
      expect(p.notes.single, contains('too long'));
      for (final hostile in ['0 ' * 500, 'A-' * 500, '1,' * 500, '(' * 1000]) {
        for (final method in ShortcodeMethod.values) {
          read(hostile, method);
        }
      }
      expect(watch.elapsedMilliseconds, lessThan(1500));
    });
  });
}
