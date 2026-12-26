import 'package:flutter_test/flutter_test.dart';
import 'package:shortcode/features/shortcode/domain/shortcode_builder.dart';
import 'package:shortcode/features/shortcode/domain/shortcode_method.dart';

void main() {
  const builder = ShortcodeBuilder();

  group('cash deposit', () {
    test('builds *153*6*SENDER*RECEIVER*AMOUNT#', () {
      final result = builder.build(
        method: ShortcodeMethod.cashDeposit,
        rawSender: '0772123456',
        rawTarget: '0710000000',
        rawAmount: '25',
      );
      expect(result.isValid, isTrue);
      expect(result.code, '*153*6*772123456*710000000*25#');
    });

    test('normalizes a +263 sender and strips its leading zero', () {
      final result = builder.build(
        method: ShortcodeMethod.cashDeposit,
        rawSender: '+263 772 123 456',
        rawTarget: '0710000000',
        rawAmount: '10',
      );
      expect(result.isValid, isTrue);
      expect(result.code, '*153*6*772123456*710000000*10#');
    });

    test('is invalid without a sender number', () {
      final result = builder.build(
        method: ShortcodeMethod.cashDeposit,
        rawTarget: '0710000000',
        rawAmount: '25',
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('sender'));
      expect(result.code, ShortcodeMethod.cashDeposit.baseCode);
    });

    test('is invalid with a malformed sender number', () {
      final result = builder.build(
        method: ShortcodeMethod.cashDeposit,
        rawSender: '12345',
        rawTarget: '0710000000',
        rawAmount: '25',
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('sender'));
    });
  });

  group('other methods are unchanged', () {
    test('agent to agent', () {
      final result = builder.build(
        method: ShortcodeMethod.agentToAgent,
        rawTarget: '12345',
        rawAmount: '25',
      );
      expect(result.code, '*153*3*12345*25#');
    });

    test('cash in', () {
      final result = builder.build(
        method: ShortcodeMethod.cashIn,
        rawTarget: '0772123456',
        rawAmount: '25',
      );
      expect(result.code, '*153*1*1*772123456*25#');
    });

    test('airtime', () {
      final result = builder.build(
        method: ShortcodeMethod.airtime,
        rawTarget: '0772123456',
        rawAmount: '5',
      );
      expect(result.code, '*153*4*0772123456*5#');
    });
  });
}
