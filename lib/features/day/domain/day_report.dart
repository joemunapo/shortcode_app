import '../../ledger/domain/ledger_entry.dart';
import 'reconciliation.dart';
import 'shift.dart';

/// A closed report. It is a frozen copy of the figures, without customer
/// names, phone numbers, references or message text: there is no field that
/// could hold them.
class DayReport {
  const DayReport({
    required this.number,
    required this.createdAt,
    required this.shop,
    required this.cashier,
    required this.openedAt,
    required this.closedAt,
    required this.cashIn,
    required this.cashInConfirmed,
    required this.cashInManual,
    required this.cashOut,
    required this.cashOutConfirmed,
    required this.cashOutManual,
    required this.movements,
    required this.commission,
    required this.unresolved,
    required this.openingCash,
    required this.expectedCash,
    required this.countedCash,
    required this.cashVariance,
    required this.openingWallet,
    required this.closingWallet,
    required this.impliedCashOut,
    required this.unreconciled,
    required this.isReconciled,
    required this.note,
    this.sharedAt,
  });

  factory DayReport.of(
    Shift shift,
    Reconciliation sums, {
    required int number,
    required DateTime createdAt,
  }) {
    final unresolved = <EntryStatus, int>{};
    for (final entry in sums.unresolved) {
      unresolved.update(entry.status, (n) => n + 1, ifAbsent: () => 1);
    }
    return DayReport(
      number: number,
      createdAt: createdAt,
      shop: shift.shop,
      cashier: shift.cashier,
      openedAt: shift.openedAt,
      closedAt: shift.closedAt!,
      cashIn: sums.cashIn,
      cashInConfirmed: sums.cashInConfirmed,
      cashInManual: sums.cashInManual,
      cashOut: sums.cashOut,
      cashOutConfirmed: sums.cashOutConfirmed,
      cashOutManual: sums.cashOutManual,
      movements: sums.movements,
      commission: sums.commission,
      unresolved: unresolved,
      openingCash: sums.openingCash,
      expectedCash: sums.expectedCash,
      countedCash: sums.countedCash,
      cashVariance: sums.cashVariance,
      openingWallet: shift.openingWallet,
      closingWallet: shift.closingWallet,
      impliedCashOut: sums.impliedCashOut,
      unreconciled: sums.unreconciled,
      isReconciled: sums.isReconciled,
      note: shift.note,
    );
  }

  factory DayReport.fromJson(Map<String, dynamic> json) {
    DateTime time(String key) =>
        DateTime.fromMillisecondsSinceEpoch(json[key] as int, isUtc: true);
    WalletReading? wallet(String key) => json[key] == null
        ? null
        : WalletReading.fromJson(json[key] as Map<String, dynamic>);
    return DayReport(
      number: json['number'] as int,
      createdAt: time('createdAt'),
      shop: json['shop'] as String,
      cashier: json['cashier'] as String,
      openedAt: time('openedAt'),
      closedAt: time('closedAt'),
      cashIn: json['cashIn'] as int,
      cashInConfirmed: json['cashInConfirmed'] as int,
      cashInManual: json['cashInManual'] as int,
      cashOut: json['cashOut'] as int,
      cashOutConfirmed: json['cashOutConfirmed'] as int,
      cashOutManual: json['cashOutManual'] as int,
      movements: [
        for (final m in json['movements'] as List<dynamic>)
          MovementTotal.fromJson(m as Map<String, dynamic>),
      ],
      commission: json['commission'] as int,
      unresolved: {
        for (final MapEntry(:key, :value)
            in (json['unresolved'] as Map<String, dynamic>).entries)
          EntryStatus.values.byName(key): value as int,
      },
      openingCash: json['openingCash'] as int?,
      expectedCash: json['expectedCash'] as int?,
      countedCash: json['countedCash'] as int?,
      cashVariance: json['cashVariance'] as int?,
      openingWallet: wallet('openingWallet'),
      closingWallet: wallet('closingWallet'),
      impliedCashOut: json['impliedCashOut'] as int?,
      unreconciled: json['unreconciled'] as int?,
      isReconciled: json['isReconciled'] as bool,
      note: json['note'] as String,
      sharedAt: json['sharedAt'] == null ? null : time('sharedAt'),
    );
  }

  final int number;
  final DateTime createdAt;
  final String shop;
  final String cashier;
  final DateTime openedAt;
  final DateTime closedAt;
  final int cashIn;
  final int cashInConfirmed;
  final int cashInManual;
  final int cashOut;
  final int cashOutConfirmed;
  final int cashOutManual;
  final List<MovementTotal> movements;
  final int commission;
  final Map<EntryStatus, int> unresolved;
  final int? openingCash;
  final int? expectedCash;
  final int? countedCash;
  final int? cashVariance;
  final WalletReading? openingWallet;
  final WalletReading? closingWallet;
  final int? impliedCashOut;
  final int? unreconciled;
  final bool isReconciled;
  final String note;

  /// When the cashier last opened the share sheet for this revision.
  final DateTime? sharedAt;

  int get unresolvedCount => unresolved.values.fold(0, (a, b) => a + b);

  /// Whether [other] reports the same figures, whatever its number or time.
  bool hasSameFigures(DayReport other) {
    Map<String, dynamic> figures(DayReport r) => r.toJson()
      ..remove('number')
      ..remove('createdAt')
      ..remove('sharedAt');
    return figures(this).toString() == figures(other).toString();
  }

  DayReport markShared(DateTime at) =>
      DayReport.fromJson(toJson()..['sharedAt'] = at.millisecondsSinceEpoch);

  Map<String, dynamic> toJson() => {
    'number': number,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'shop': shop,
    'cashier': cashier,
    'openedAt': openedAt.millisecondsSinceEpoch,
    'closedAt': closedAt.millisecondsSinceEpoch,
    'cashIn': cashIn,
    'cashInConfirmed': cashInConfirmed,
    'cashInManual': cashInManual,
    'cashOut': cashOut,
    'cashOutConfirmed': cashOutConfirmed,
    'cashOutManual': cashOutManual,
    'movements': [for (final m in movements) m.toJson()],
    'commission': commission,
    'unresolved': {
      for (final status in EntryStatus.values) status.name: ?unresolved[status],
    },
    'openingCash': ?openingCash,
    'expectedCash': ?expectedCash,
    'countedCash': ?countedCash,
    'cashVariance': ?cashVariance,
    'openingWallet': ?openingWallet?.toJson(),
    'closingWallet': ?closingWallet?.toJson(),
    'impliedCashOut': ?impliedCashOut,
    'unreconciled': ?unreconciled,
    'isReconciled': isReconciled,
    'note': note,
    'sharedAt': ?sharedAt?.millisecondsSinceEpoch,
  };
}
