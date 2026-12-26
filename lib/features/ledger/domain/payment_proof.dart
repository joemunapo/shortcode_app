import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/share_document.dart';
import 'ledger_entry.dart';

/// The only facts a proof of payment may carry. There is no field for a
/// balance, commission, phone number, agent code or message text.
class PaymentProof {
  const PaymentProof._({
    required this.operation,
    required this.isCashOut,
    required this.currency,
    required this.amountMinor,
    required this.name,
    required this.at,
    required this.isImportTime,
    required this.receivedTime,
    required this.reference,
  });

  /// Null unless an imported SMS confirms the payment.
  static PaymentProof? of(LedgerEntry entry) {
    if (!entry.canShareProof) return null;
    return PaymentProof._(
      operation: entry.kind.label,
      isCashOut: entry.kind == EntryKind.cashOut,
      currency: entry.currency,
      amountMinor: entry.amountMinor!,
      name: entry.name,
      at: entry.occurredAt,
      isImportTime: entry.timeSource == TimeSource.imported,
      receivedTime: entry.timeSource == TimeSource.received,
      reference: entry.reference!,
    );
  }

  final String operation;
  final bool isCashOut;
  final Currency currency;
  final int amountMinor;
  final String? name;
  final DateTime at;

  /// EcoCash messages carry no time. When the dial is not known either, the
  /// image says when the message was imported and claims no payment time.
  final bool isImportTime;
  final bool receivedTime;
  final String reference;

  ShareDocument toDocument() => ShareDocument([
    DocHeading('Payment record', operation),
    DocAmount(currency.code, formatMinor(amountMinor)),
    const DocRule(),
    if (name != null) DocRow(isCashOut ? 'From' : 'Recipient', name!),
    if (receivedTime)
      DocRow('SMS received', '${formatDate(at)}, ${formatClock(at)} CAT')
    else if (isImportTime)
      DocRow('Imported', '${formatDate(at)}, ${formatClock(at)} CAT')
    else ...[
      DocRow('Date', formatDate(at)),
      DocRow('Time', '${formatClock(at)} CAT'),
    ],
    DocRow('Reference', reference),
    const DocRule(),
    const DocBrand(),
  ]);
}
