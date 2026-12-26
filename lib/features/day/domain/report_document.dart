import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/share_document.dart';
import '../../ledger/domain/ledger_entry.dart';
import 'day_report.dart';
import 'reconciliation.dart';
import 'shift.dart';

/// The end-of-day image. [DayReport] has no customer names, numbers or
/// references, so none can appear here.
ShareDocument reportDocument(DayReport r) {
  String wallet(String label, WalletReading? reading) => reading == null
      ? label
      : '$label · ${reading.source.label} ${_at(reading.at, r)}';
  final shop = [
    if (r.shop.isNotEmpty) r.shop,
    if (r.cashier.isNotEmpty) 'Cashier ${r.cashier}',
  ].join(' · ');
  final isOneDay = isSameHarareDay(r.openedAt, r.closedAt);
  final end = isOneDay
      ? formatClock(r.closedAt)
      : '${formatDay(r.closedAt)} ${formatClock(r.closedAt)}';

  return ShareDocument([
    DocHeading(
      'Daily report',
      r.isReconciled ? 'Reconciled' : 'Provisional',
      isLarge: true,
    ),
    if (shop.isNotEmpty) DocText(shop),
    DocText(
      '${formatDay(r.openedAt)} ${toHarareWallClock(r.openedAt).year} · '
      '${formatClock(r.openedAt)}–$end · USD',
    ),
    const DocRule(),
    const DocSection('Customers'),
    DocRow(
      _counted('Cash In', r.cashInConfirmed, r.cashInManual),
      formatMoney(r.cashIn),
    ),
    DocRow(
      _counted('Cash Out', r.cashOutConfirmed, r.cashOutManual),
      formatMoney(r.cashOut),
    ),
    const DocRule(),
    const DocSection('Cash drawer'),
    DocRow(
      'Opening · ${formatClock(r.openedAt)}',
      formatMoneyOrUnknown(r.openingCash),
    ),
    DocRow('Expected closing', formatMoneyOrUnknown(r.expectedCash)),
    DocRow('Counted closing', formatMoneyOrUnknown(r.countedCash)),
    DocRow('Variance', formatMoneyOrUnknown(r.cashVariance)),
    const DocRule(),
    const DocSection('EcoCash wallet'),
    DocRow(
      wallet('Opening', r.openingWallet),
      formatMoneyOrUnknown(r.openingWallet?.minor),
    ),
    DocRow(
      wallet('Closing', r.closingWallet),
      formatMoneyOrUnknown(r.closingWallet?.minor),
    ),
    DocRow('Implied Cash Out', formatMoneyOrUnknown(r.impliedCashOut)),
    DocRow('Unreconciled', formatMoneyOrUnknown(r.unreconciled)),
    const DocRule(),
    const DocSection('Other'),
    if (r.movements.isEmpty)
      const DocRow('Movements', 'None')
    else
      for (final m in r.movements)
        DocRow(m.kind.label, movementValue(m, showCurrency: true)),
    DocRow('Commission', formatMoney(r.commission)),
    const DocText('Not profit'),
    if (r.movements.any(
      (m) => m.kind == EntryKind.floatFunding && m.walletMinor > 0,
    ))
      const DocText('Float received · Not earnings'),
    DocRow('To review', _toReview(r.unresolved)),
    if (r.note.isNotEmpty) ...[const DocRule(), DocText('Note: ${r.note}')],
    const DocRule(),
    DocBrand('Revision ${r.number} · ${formatClock(r.createdAt)}'),
  ]);
}

String _at(DateTime time, DayReport r) => isSameHarareDay(time, r.openedAt)
    ? formatClock(time)
    : '${formatDay(time)} ${formatClock(time)}';

String _counted(String label, int confirmed, int manual) => [
  label,
  if (confirmed > 0) '$confirmed confirmed',
  if (manual > 0) '$manual recorded',
].join(' · ');

String _toReview(Map<EntryStatus, int> unresolved) => unresolved.isEmpty
    ? 'None'
    : [
        for (final MapEntry(:key, :value) in unresolved.entries)
          '$value ${key == EntryStatus.awaiting ? 'waiting for SMS' : key.label.toLowerCase()}',
      ].join('\n');

/// `Cash −20.00 · Wallet +500.00`
String movementValue(MovementTotal m, {bool showCurrency = false}) {
  String part(String label, int minor) =>
      '$label ${showCurrency ? 'USD ' : ''}${minor > 0 ? '+' : ''}${formatMinor(minor)}';
  final parts = [
    if (m.cashMinor != 0) part('Cash', m.cashMinor),
    if (m.walletMinor != 0) part('Wallet', m.walletMinor),
  ];
  if (parts.isEmpty) return showCurrency ? formatMoney(0) : '0.00';
  return parts.join(' · ');
}
