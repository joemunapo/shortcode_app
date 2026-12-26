import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../domain/reconciliation.dart';
import '../domain/shift.dart';
import 'day_widgets.dart';
import 'record_sheets.dart';
import 'report_page.dart';

Future<void> openCloseShift(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => const LockGate(child: CloseShiftPage()),
      ),
    );

class CloseShiftPage extends StatefulWidget {
  const CloseShiftPage({super.key});

  @override
  State<CloseShiftPage> createState() => _CloseShiftPageState();
}

class _CloseShiftPageState extends State<CloseShiftPage> {
  final _cash = TextEditingController();
  final _wallet = TextEditingController();
  final _note = TextEditingController();

  /// Set while the wallet field still holds the balance from an SMS.
  DateTime? _smsAt;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final ledger = AppScope.read(context).ledger;
    final last = ledger.lastBalance;
    final shift = ledger.openShift;
    // A balance from before the shift says nothing about how it ended.
    if (last != null && shift != null && shift.covers(last.occurredAt)) {
      _wallet.text = formatMinor(last.walletBalanceMinor!);
      _smsAt = last.occurredAt;
    }
  }

  @override
  void dispose() {
    for (final c in [_cash, _wallet, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  static bool _isBad(TextEditingController c) =>
      c.text.trim().isNotEmpty && parseMinor(c.text) == null;

  Future<void> _close() async {
    if (_isSaving || _isBad(_cash) || _isBad(_wallet)) return;
    setState(() => _isSaving = true);
    final ledger = AppScope.read(context).ledger;
    final navigator = Navigator.of(context);
    final wallet = parseMinor(_wallet.text);
    final closed = await ledger.closeShift(
      countedCash: parseMinor(_cash.text),
      closingWallet: wallet == null
          ? null
          : _smsAt != null
          ? WalletReading(wallet, BalanceSource.lastSms, _smsAt!)
          : WalletReading(wallet, BalanceSource.checked, ledger.now()),
      note: _note.text,
    );
    if (!navigator.mounted) return;
    if (closed == null) {
      navigator.pop();
    } else {
      await navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => ReportPage(shiftId: closed.id)),
      );
    }
  }

  /// What the figures suggest. It is never recorded for the cashier.
  static String? _hint(Reconciliation r) {
    final cash = r.cashVariance, gap = r.unreconciled;
    if (cash != null && cash < 0) {
      final short = '${formatMoney(-cash)} short.';
      return gap != null && gap > 0
          ? '$short Did you miss a Cash Out?'
          : '$short Count again.';
    }
    if (cash != null && cash > 0) {
      return '${formatMoney(cash)} over. Count again.';
    }
    if (gap != null && gap > 0) {
      return '${formatMoney(gap)} left the drawer unrecorded. '
          'Did you miss a Cash Out?';
    }
    if (gap != null && gap < 0) {
      return 'Recorded Cash Out is ${formatMoney(-gap)} too high.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ledger = AppScope.of(context).ledger;
    final shift = ledger.openShift;
    if (shift == null) {
      return const PageScaffold(title: 'Close shift', children: []);
    }
    final now = ledger.now();
    final sums = ledger.reconcile(
      shift,
      countedCash: parseMinor(_cash.text),
      closingWallet: parseMinor(_wallet.text),
    );
    final hint = _hint(sums);
    final outs = sums.cashOutConfirmed + sums.cashOutManual;

    return PageScaffold(
      title: 'Close shift',
      children: [
        FormFieldBox(
          controller: _cash,
          label: 'Cash in drawer',
          hint: '220.00',
          isMoney: true,
          autofocus: true,
          error: _isBad(_cash) ? amountError : null,
          onChanged: (_) => setState(() {}),
        ),
        FormFieldBox(
          controller: _wallet,
          label: 'Closing wallet balance',
          hint: '400.00',
          helper: _smsAt == null
              ? null
              : 'From SMS, ${formatWhen(_smsAt!, now)}',
          isMoney: true,
          error: _isBad(_wallet) ? amountError : null,
          onChanged: (_) => setState(() => _smsAt = null),
        ),
        Panel(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Column(
            children: [
              SectionTitle(
                'Reconciliation',
                trailing: ReconciledPill(isReconciled: sums.isReconciled),
              ),
              FigureRow(
                'Expected cash',
                formatFigureOrUnknown(sums.expectedCash),
                detail: expectedCashSum(sums),
              ),
              FigureRow(
                'Counted cash',
                formatFigureOrUnknown(sums.countedCash),
              ),
              FigureRow(
                'Cash variance',
                formatFigureOrUnknown(sums.cashVariance),
                isStrong: true,
                color: gapColor(context, sums.cashVariance),
              ),
              FigureRow(
                'Implied Cash Out',
                formatFigureOrUnknown(sums.impliedCashOut),
                detail: impliedCashOutSum(sums),
              ),
              FigureRow(
                'Recorded Cash Out',
                formatFigure(sums.cashOut),
                detail: records(outs),
              ),
              FigureRow(
                'Unreconciled',
                formatFigureOrUnknown(sums.unreconciled),
                isStrong: true,
                color: gapColor(context, sums.unreconciled),
                isLast: sums.unresolved.isEmpty,
              ),
              if (sums.unresolved.isNotEmpty)
                FigureRow(
                  'To review',
                  records(sums.unresolved.length),
                  isLast: true,
                ),
            ],
          ),
        ),
        if (hint != null) Notice(hint, icon: Icons.warning_amber_rounded),
        OutlinedButton.icon(
          onPressed: () => showCashOutSheet(context),
          icon: const Icon(Icons.south_east_rounded, size: 20),
          label: const Text('Add Cash Out'),
        ),
        FormFieldBox(
          controller: _note,
          label: 'Note (optional)',
          hint: 'Drawer counted twice',
          maxLines: 3,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
        ),
        ElevatedButton.icon(
          onPressed: _isSaving || _isBad(_cash) || _isBad(_wallet)
              ? null
              : _close,
          icon: const Icon(Icons.lock_outline_rounded, size: 21),
          label: const Text('Close shift'),
        ),
      ],
    );
  }
}
