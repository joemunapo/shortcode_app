import '../../../core/money.dart';
import '../../ledger/domain/ledger_entry.dart';
import 'shift.dart';

/// Net effect of one kind of movement other than customer Cash In and Out.
class MovementTotal {
  const MovementTotal(this.kind, this.cashMinor, this.walletMinor);

  factory MovementTotal.fromJson(Map<String, dynamic> json) => MovementTotal(
    EntryKind.values.byName(json['kind'] as String),
    json['cash'] as int,
    json['wallet'] as int,
  );

  final EntryKind kind;
  final int cashMinor;
  final int walletMinor;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'cash': cashMinor,
    'wallet': walletMinor,
  };
}

/// The sums for one shift, in USD. Anything never recorded stays null.
class Reconciliation {
  const Reconciliation({
    required this.cashIn,
    required this.cashInDrawer,
    required this.cashInConfirmed,
    required this.cashInManual,
    required this.cashOut,
    required this.cashOutConfirmed,
    required this.cashOutManual,
    required this.movements,
    required this.commission,
    required this.unresolved,
    required this.openingCash,
    required this.countedCash,
    required this.openingWallet,
    required this.closingWallet,
  });

  factory Reconciliation.of(
    Shift shift,
    Iterable<LedgerEntry> entries, {
    int? countedCash,
    int? closingWallet,
  }) {
    var cashIn = 0, cashInConfirmed = 0, cashInManual = 0;
    var cashOut = 0, cashOutConfirmed = 0, cashOutManual = 0;
    var cashInDrawer = 0;
    var commission = 0;
    final cash = <EntryKind, int>{}, wallet = <EntryKind, int>{};
    final unresolved = <LedgerEntry>[];

    for (final e in entries) {
      if (e.currency != Currency.usd || !shift.covers(e.occurredAt)) continue;
      if (e.status.isUnresolved) unresolved.add(e);
      if (!e.counts) continue;
      final confirmed = e.status == EntryStatus.confirmed;
      commission += e.commissionMinor ?? 0;
      if (e.kind == EntryKind.cashIn) {
        cashIn += e.amountMinor!;
        cashInDrawer += e.cashMinor;
        confirmed ? cashInConfirmed++ : cashInManual++;
      } else if (e.kind == EntryKind.cashOut) {
        cashOut += e.amountMinor!;
        confirmed ? cashOutConfirmed++ : cashOutManual++;
      } else {
        cash.update(
          e.kind,
          (v) => v + e.cashMinor,
          ifAbsent: () => e.cashMinor,
        );
        wallet.update(
          e.kind,
          (v) => v + e.walletMinor,
          ifAbsent: () => e.walletMinor,
        );
      }
    }

    return Reconciliation(
      cashIn: cashIn,
      cashInDrawer: cashInDrawer,
      cashInConfirmed: cashInConfirmed,
      cashInManual: cashInManual,
      cashOut: cashOut,
      cashOutConfirmed: cashOutConfirmed,
      cashOutManual: cashOutManual,
      movements: [
        for (final kind in EntryKind.values)
          if (cash.containsKey(kind))
            MovementTotal(kind, cash[kind]!, wallet[kind]!),
      ],
      commission: commission,
      unresolved: unresolved,
      openingCash: shift.openingCash,
      countedCash: countedCash ?? shift.countedCash,
      openingWallet: shift.openingWallet?.minor,
      closingWallet: closingWallet ?? shift.closingWallet?.minor,
    );
  }

  final int cashIn;

  /// The signed drawer effect can differ from the amount the wallet sent.
  final int cashInDrawer;
  final int cashInConfirmed;
  final int cashInManual;

  /// Cash Outs somebody recorded. Never filled in from [impliedCashOut].
  final int cashOut;
  final int cashOutConfirmed;
  final int cashOutManual;
  final List<MovementTotal> movements;
  final int commission;
  final List<LedgerEntry> unresolved;
  final int? openingCash;
  final int? countedCash;
  final int? openingWallet;
  final int? closingWallet;

  int get otherCash => movements.fold(0, (sum, m) => sum + m.cashMinor);
  int get otherWallet => movements.fold(0, (sum, m) => sum + m.walletMinor);

  /// Opening cash + Cash In − Cash Out + other physical movements.
  int? get expectedCash => openingCash == null
      ? null
      : openingCash! + cashInDrawer - cashOut + otherCash;

  int? get cashVariance => countedCash == null || expectedCash == null
      ? null
      : countedCash! - expectedCash!;

  /// Closing wallet − opening wallet + Cash In − other net wallet credits.
  int? get impliedCashOut => openingWallet == null || closingWallet == null
      ? null
      : closingWallet! - openingWallet! + cashIn - otherWallet;

  /// Positive when the wallet suggests a Cash Out nobody recorded.
  int? get unreconciled =>
      impliedCashOut == null ? null : impliedCashOut! - cashOut;

  bool get isReconciled =>
      cashVariance == 0 && unreconciled == 0 && unresolved.isEmpty;
}
