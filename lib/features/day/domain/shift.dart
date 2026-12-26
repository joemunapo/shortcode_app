import 'day_report.dart';

enum BalanceSource {
  lastSms('SMS'),
  checked('typed');

  const BalanceSource(this.label);

  final String label;
}

/// A wallet balance somebody saw, with when and where. Never calculated.
class WalletReading {
  const WalletReading(this.minor, this.source, this.at);

  factory WalletReading.fromJson(Map<String, dynamic> json) => WalletReading(
    json['minor'] as int,
    BalanceSource.values.byName(json['source'] as String),
    DateTime.fromMillisecondsSinceEpoch(json['at'] as int, isUtc: true),
  );

  final int minor;
  final BalanceSource source;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'minor': minor,
    'source': source.name,
    'at': at.millisecondsSinceEpoch,
  };
}

/// One USD shift. It may cross midnight.
class Shift {
  const Shift({
    required this.id,
    required this.shop,
    required this.cashier,
    required this.openedAt,
    this.openingCash,
    this.openingWallet,
    this.closedAt,
    this.countedCash,
    this.closingWallet,
    this.note = '',
    this.revisions = const [],
  });

  factory Shift.fromJson(Map<String, dynamic> json) {
    WalletReading? wallet(String key) => json[key] == null
        ? null
        : WalletReading.fromJson(json[key] as Map<String, dynamic>);
    return Shift(
      id: json['id'] as String,
      shop: json['shop'] as String,
      cashier: json['cashier'] as String,
      openedAt: DateTime.fromMillisecondsSinceEpoch(
        json['openedAt'] as int,
        isUtc: true,
      ),
      openingCash: json['openingCash'] as int?,
      openingWallet: wallet('openingWallet'),
      closedAt: json['closedAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              json['closedAt'] as int,
              isUtc: true,
            ),
      countedCash: json['countedCash'] as int?,
      closingWallet: wallet('closingWallet'),
      note: json['note'] as String? ?? '',
      revisions: [
        for (final r in json['revisions'] as List<dynamic>? ?? const [])
          DayReport.fromJson(r as Map<String, dynamic>),
      ],
    );
  }

  final String id;
  final String shop;
  final String cashier;
  final DateTime openedAt;

  /// Null means it was not recorded, which is not the same as zero.
  final int? openingCash;
  final WalletReading? openingWallet;
  final DateTime? closedAt;
  final int? countedCash;
  final WalletReading? closingWallet;
  final String note;

  /// Reports, oldest first. They are added to, never edited.
  final List<DayReport> revisions;

  bool get isOpen => closedAt == null;

  /// The opening instant belongs to the opening count, not to the shift, so
  /// nothing is counted twice or in two shifts.
  bool covers(DateTime time) =>
      time.isAfter(openedAt) && (closedAt == null || !time.isAfter(closedAt!));

  Shift close({
    required DateTime at,
    required int? countedCash,
    required WalletReading? closingWallet,
    required String note,
  }) => Shift(
    id: id,
    shop: shop,
    cashier: cashier,
    openedAt: openedAt,
    openingCash: openingCash,
    openingWallet: openingWallet,
    closedAt: at,
    countedCash: countedCash,
    closingWallet: closingWallet,
    note: note,
    revisions: revisions,
  );

  Shift withRevisions(List<DayReport> revisions) => Shift(
    id: id,
    shop: shop,
    cashier: cashier,
    openedAt: openedAt,
    openingCash: openingCash,
    openingWallet: openingWallet,
    closedAt: closedAt,
    countedCash: countedCash,
    closingWallet: closingWallet,
    note: note,
    revisions: revisions,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'shop': shop,
    'cashier': cashier,
    'openedAt': openedAt.millisecondsSinceEpoch,
    'openingCash': ?openingCash,
    'openingWallet': ?openingWallet?.toJson(),
    'closedAt': ?closedAt?.millisecondsSinceEpoch,
    'countedCash': ?countedCash,
    'closingWallet': ?closingWallet?.toJson(),
    if (note.isNotEmpty) 'note': note,
    'revisions': [for (final r in revisions) r.toJson()],
  };
}
