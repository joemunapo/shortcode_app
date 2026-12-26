import 'package:flutter/material.dart';

import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../ledger/presentation/balance_history_page.dart' show countLine;
import '../domain/reconciliation.dart';
import '../domain/report_document.dart' show movementValue;

const amountError = 'Enter an amount like 120.00.';

/// `120` for whole dollars and `120.50` otherwise, for the sums under a total.
String shortAmount(int minor) {
  final text = formatMinor(minor);
  return text.endsWith('.00') ? text.substring(0, text.length - 3) : text;
}

/// `+ 20` or `− 20`, or nothing for zero.
String signedPart(int minor) =>
    minor == 0 ? '' : ' ${minor < 0 ? '−' : '+'} ${shortAmount(minor.abs())}';

String records(int count) => count == 1 ? '1 record' : '$count records';

String? expectedCashSum(Reconciliation r) => r.openingCash == null
    ? 'No opening cash'
    : '${shortAmount(r.openingCash!)}${signedPart(r.cashInDrawer)}'
          '${signedPart(-r.cashOut)}${signedPart(r.otherCash)}';

String? impliedCashOutSum(Reconciliation r) {
  if (r.openingWallet == null) return 'No opening balance';
  if (r.closingWallet == null) return 'No closing balance yet';
  return '${shortAmount(r.closingWallet!)}${signedPart(-r.openingWallet!)}'
      '${signedPart(r.cashIn)}${signedPart(-r.otherWallet)}';
}

/// Red for a gap, green for none and plain for a figure nobody recorded.
Color? gapColor(BuildContext context, int? minor) => minor == null
    ? null
    : minor == 0
    ? context.palette.accent
    : context.palette.danger;

class ReconciledPill extends StatelessWidget {
  const ReconciledPill({required this.isReconciled, super.key});

  final bool isReconciled;

  @override
  Widget build(BuildContext context) => isReconciled
      ? const StatusPill(
          'Reconciled',
          icon: Icons.check_rounded,
          tone: Tone.good,
        )
      : const StatusPill(
          'Provisional',
          icon: Icons.schedule_rounded,
          tone: Tone.warning,
        );
}

/// Running totals of an open shift.
class ShiftTotals extends StatelessWidget {
  const ShiftTotals({required this.title, required this.sums, super.key});

  final String title;
  final Reconciliation sums;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          SectionTitle(title),
          FigureRow(
            'Cash In',
            formatFigure(sums.cashIn),
            detail: countLine(sums.cashInConfirmed, sums.cashInManual),
          ),
          FigureRow(
            'Cash Out',
            formatFigure(sums.cashOut),
            detail: countLine(sums.cashOutConfirmed, sums.cashOutManual),
          ),
          if (sums.movements.isEmpty)
            const FigureRow('Movements', 'None')
          else
            for (final m in sums.movements)
              FigureRow(m.kind.label, movementValue(m)),
          FigureRow(
            'Expected cash',
            formatFigureOrUnknown(sums.expectedCash),
            detail: expectedCashSum(sums),
            isStrong: true,
          ),
          FigureRow(
            'Implied Cash Out',
            formatFigureOrUnknown(sums.impliedCashOut),
            detail: impliedCashOutSum(sums),
            isLast: true,
          ),
        ],
      ),
    );
  }
}
