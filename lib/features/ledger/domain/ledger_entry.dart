import '../../../core/money.dart';
import '../../shortcode/domain/shortcode_method.dart';

enum EntryKind {
  cashIn('Cash In'),
  cashOut('Cash Out'),
  agentToAgent('Agent to Agent'),
  airtime('Buy Airtime'),
  cashDeposit('Cash Deposit'),
  floatFunding('Float funding'),
  bankDeposit('Bank deposit'),
  expense('Expense'),
  commission('Commission'),
  fee('Fee'),
  reversal('Reversal'),
  commissionBalance('Commission balance'),
  unknown('EcoCash SMS');

  const EntryKind(this.label);

  final String label;

  static EntryKind ofMethod(ShortcodeMethod method) => switch (method) {
    ShortcodeMethod.agentToAgent => agentToAgent,
    ShortcodeMethod.cashIn => cashIn,
    ShortcodeMethod.airtime => airtime,
    ShortcodeMethod.cashDeposit => cashDeposit,
  };

  ShortcodeMethod? get method => switch (this) {
    agentToAgent => ShortcodeMethod.agentToAgent,
    cashIn => ShortcodeMethod.cashIn,
    airtime => ShortcodeMethod.airtime,
    cashDeposit => ShortcodeMethod.cashDeposit,
    _ => null,
  };

  /// Kinds the cashier can record by hand as "other movement".
  static const movements = [
    floatFunding,
    agentToAgent,
    bankDeposit,
    expense,
    commission,
    fee,
    reversal,
  ];

  /// What a completed transaction of this kind does to the cash drawer. A
  /// customer hands over cash for a Cash In, a deposit or airtime. Editable
  /// per record, because an agent may give airtime away or sell float for cash.
  Flow get usualCash => switch (this) {
    cashIn || airtime || cashDeposit => Flow.into,
    cashOut => Flow.out,
    _ => Flow.none,
  };

  Flow get usualWallet => switch (this) {
    cashIn || airtime || cashDeposit || agentToAgent => Flow.out,
    cashOut || floatFunding => Flow.into,
    _ => Flow.none,
  };
}

enum Flow {
  none(0),
  into(1),
  out(-1);

  const Flow(this.sign);

  final int sign;
}

enum EntryStatus {
  /// Dialled. Nothing says yet whether it was paid.
  awaiting('Waiting for SMS'),
  confirmed('Confirmed'),
  manual('Recorded'),

  /// An SMS without a dial or record that it belongs to.
  unmatched('Unmatched'),
  needsReview('Needs review'),
  reversed('Reversed'),
  disputed('Disputed'),

  /// The agent said the dial did not go through.
  notCompleted('Failed');

  const EntryStatus(this.label);

  final String label;

  /// Only these count in totals.
  bool get counts => this == confirmed || this == manual;

  bool get isUnresolved =>
      this == awaiting ||
      this == unmatched ||
      this == needsReview ||
      this == disputed;
}

enum EntrySource {
  dial('Dialled here'),
  smsPasted('Pasted SMS'),
  smsShared('Shared SMS'),
  smsInbox('Automatic import'),
  manual('Recorded by hand');

  const EntrySource(this.label);

  final String label;
}

/// Where [LedgerEntry.occurredAt] came from. EcoCash messages carry no time.
enum TimeSource {
  dialled('dialled'),
  imported('imported'),
  received('received'),
  entered('entered');

  const TimeSource(this.label);

  final String label;
}

enum ReviewReason {
  incomplete('Details missing.'),
  conflict('This reference is saved with other details.');

  const ReviewReason(this.label);

  final String label;
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.kind,
    required this.status,
    required this.source,
    required this.createdAt,
    required this.occurredAt,
    required this.timeSource,
    this.currency = Currency.usd,
    this.amountMinor,
    this.cash = Flow.none,
    this.wallet = Flow.none,
    this.reference,
    this.name,
    this.number,
    this.sender,
    this.commissionMinor,
    this.walletBalanceMinor,
    this.commissionBalanceMinor,
    this.smsSource,
    this.smsAt,
    this.checkedInEcoCash = false,
    this.reviewReason,
    this.previousStatus,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> json) {
    T byName<T extends Enum>(List<T> values, String key) =>
        values.byName(json[key] as String);
    DateTime time(String key) =>
        DateTime.fromMillisecondsSinceEpoch(json[key] as int, isUtc: true);
    return LedgerEntry(
      id: json['id'] as String,
      kind: byName(EntryKind.values, 'kind'),
      status: byName(EntryStatus.values, 'status'),
      source: byName(EntrySource.values, 'source'),
      createdAt: time('createdAt'),
      occurredAt: time('occurredAt'),
      timeSource: byName(TimeSource.values, 'timeSource'),
      currency: byName(Currency.values, 'currency'),
      amountMinor: json['amount'] as int?,
      cash: byName(Flow.values, 'cash'),
      wallet: byName(Flow.values, 'wallet'),
      reference: json['reference'] as String?,
      name: json['name'] as String?,
      number: json['number'] as String?,
      sender: json['sender'] as String?,
      commissionMinor: json['commission'] as int?,
      walletBalanceMinor: json['walletBalance'] as int?,
      commissionBalanceMinor: json['commissionBalance'] as int?,
      smsSource: json['smsSource'] == null
          ? null
          : byName(EntrySource.values, 'smsSource'),
      smsAt: json['smsAt'] == null ? null : time('smsAt'),
      checkedInEcoCash: json['checked'] as bool? ?? false,
      reviewReason: json['reviewReason'] == null
          ? null
          : byName(ReviewReason.values, 'reviewReason'),
      previousStatus: json['previousStatus'] == null
          ? null
          : byName(EntryStatus.values, 'previousStatus'),
    );
  }

  final String id;
  final EntryKind kind;
  final EntryStatus status;
  final EntrySource source;

  /// When the phone stored it. Never changes, even for late messages.
  final DateTime createdAt;

  /// When it happened, as far as known. Decides which shift it belongs to.
  final DateTime occurredAt;
  final TimeSource timeSource;
  final Currency currency;
  final int? amountMinor;
  final Flow cash;
  final Flow wallet;
  final String? reference;
  final String? name;

  /// The dialled phone number or agent code.
  final String? number;
  final String? sender;
  final int? commissionMinor;

  /// Wallet balance stated by the SMS. An observation, never calculated.
  final int? walletBalanceMinor;
  final int? commissionBalanceMinor;
  final EntrySource? smsSource;
  final DateTime? smsAt;
  final bool checkedInEcoCash;
  final ReviewReason? reviewReason;

  /// Restores the entry when a reversed or disputed mark is removed.
  final EntryStatus? previousStatus;

  bool get hasSms => smsSource != null;
  bool get counts => status.counts && amountMinor != null;
  int get cashMinor => counts ? cash.sign * amountMinor! : 0;
  int get walletMinor => counts ? wallet.sign * amountMinor! : 0;

  /// Proof of payment needs an actual confirmation message.
  bool get canShareProof =>
      status == EntryStatus.confirmed &&
      hasSms &&
      reference != null &&
      amountMinor != null &&
      kind != EntryKind.floatFunding &&
      kind != EntryKind.commissionBalance;

  LedgerEntry copyWith({
    EntryKind? kind,
    EntryStatus? status,
    DateTime? occurredAt,
    TimeSource? timeSource,
    Flow? cash,
    Flow? wallet,
    String? reference,
    String? name,
    String? number,
    int? commissionMinor,
    int? walletBalanceMinor,
    int? commissionBalanceMinor,
    EntrySource? smsSource,
    DateTime? smsAt,
    EntryStatus? Function()? previousStatus,
  }) {
    return LedgerEntry(
      id: id,
      kind: kind ?? this.kind,
      status: status ?? this.status,
      source: source,
      createdAt: createdAt,
      occurredAt: occurredAt ?? this.occurredAt,
      timeSource: timeSource ?? this.timeSource,
      currency: currency,
      amountMinor: amountMinor,
      cash: cash ?? this.cash,
      wallet: wallet ?? this.wallet,
      reference: reference ?? this.reference,
      name: name ?? this.name,
      number: number ?? this.number,
      sender: sender,
      commissionMinor: commissionMinor ?? this.commissionMinor,
      walletBalanceMinor: walletBalanceMinor ?? this.walletBalanceMinor,
      commissionBalanceMinor:
          commissionBalanceMinor ?? this.commissionBalanceMinor,
      smsSource: smsSource ?? this.smsSource,
      smsAt: smsAt ?? this.smsAt,
      checkedInEcoCash: checkedInEcoCash,
      reviewReason: reviewReason,
      previousStatus: previousStatus == null
          ? this.previousStatus
          : previousStatus(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'status': status.name,
    'source': source.name,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'occurredAt': occurredAt.millisecondsSinceEpoch,
    'timeSource': timeSource.name,
    'currency': currency.name,
    'cash': cash.name,
    'wallet': wallet.name,
    'amount': ?amountMinor,
    'reference': ?reference,
    'name': ?name,
    'number': ?number,
    'sender': ?sender,
    'commission': ?commissionMinor,
    'walletBalance': ?walletBalanceMinor,
    'commissionBalance': ?commissionBalanceMinor,
    'smsSource': ?smsSource?.name,
    'smsAt': ?smsAt?.millisecondsSinceEpoch,
    if (checkedInEcoCash) 'checked': true,
    'reviewReason': ?reviewReason?.name,
    'previousStatus': ?previousStatus?.name,
  };
}
