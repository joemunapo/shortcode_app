import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../ledger/presentation/balance_history_page.dart' show countLine;
import '../../ledger/presentation/entry_widgets.dart';
import '../../ledger/presentation/transaction_page.dart';
import '../domain/shift.dart';
import 'close_shift_page.dart';
import 'day_widgets.dart';
import 'open_shift_page.dart';
import 'record_sheets.dart';
import 'report_page.dart';

class DayPage extends StatelessWidget {
  const DayPage({required this.onReview, super.key});

  /// Shows what needs review in Activity.
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final ledger = services.ledger;
    final open = ledger.openShift;
    final closed = ledger.lastClosedShift;

    return SafeArea(
      bottom: false,
      child: ContentList(
        topPadding: 8,
        maxWidth: AppLayout.maxWideWidth,
        children: [
          ScreenTitle(
            'Day',
            trailing: closed == null
                ? null
                : TextButton.icon(
                    onPressed: () => openReports(context),
                    icon: const Icon(Icons.description_outlined, size: 19),
                    label: const Text('Reports'),
                  ),
          ),
          if (ledger.loadFailed || ledger.saveFailed)
            StorageNotice(
              loadFailed: ledger.loadFailed,
              saveFailed: ledger.saveFailed,
            ),
          if (open == null)
            TwoPane(
              first: [_noShift(context, isReady: ledger.isLoaded)],
              second: [
                if (closed != null) _lastShift(context, closed, ledger.now()),
              ],
            )
          else
            ..._openShift(context, services, open),
        ],
      ),
    );
  }

  Widget _noShift(BuildContext context, {required bool isReady}) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('No shift open', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Count the drawer to start.',
          style: TextStyle(color: context.palette.muted, fontSize: 14),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: isReady ? () => openOpenShift(context) : null,
          icon: const Icon(Icons.point_of_sale_rounded, size: 21),
          label: const Text('Open shift'),
        ),
      ],
    ),
  );

  Widget _lastShift(BuildContext context, Shift shift, DateTime now) {
    final report = shift.revisions.last;
    final isYesterday = isSameHarareDay(
      shift.closedAt!,
      now.subtract(const Duration(days: 1)),
    );
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          SectionTitle(
            isSameHarareDay(shift.closedAt!, now)
                ? 'Today'
                : isYesterday
                ? 'Yesterday'
                : formatDay(shift.closedAt!),
            trailing: TextButton.icon(
              onPressed: () => openReport(context, shift.id),
              icon: const Icon(Icons.description_outlined, size: 19),
              label: const Text('Report'),
            ),
          ),
          FigureRow(
            'Cash In',
            formatFigure(report.cashIn),
            detail: countLine(report.cashInConfirmed, report.cashInManual),
          ),
          FigureRow(
            'Cash Out',
            formatFigure(report.cashOut),
            detail: countLine(report.cashOutConfirmed, report.cashOutManual),
          ),
          FigureRow(
            'Cash variance',
            formatFigureOrUnknown(report.cashVariance),
            detail: report.isReconciled ? 'Reconciled' : 'Provisional',
            color: gapColor(context, report.cashVariance),
            isLast: true,
          ),
        ],
      ),
    );
  }

  List<Widget> _openShift(
    BuildContext context,
    AppServices services,
    Shift shift,
  ) {
    final ledger = services.ledger;
    final now = ledger.now();
    final sums = ledger.reconcile(shift);
    final p = context.palette;
    final who = [
      shift.shop,
      shift.cashier,
    ].where((name) => name.isNotEmpty).join(' · ');
    final wallet = shift.openingWallet;
    final isHidden = services.lock.isBalanceHidden;

    final status = Panel(
      child: Column(
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (who.isNotEmpty)
                      Text(who, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      '${formatDay(shift.openedAt)} · since '
                      '${formatClock(shift.openedAt)}',
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const StatusPill(
                'Shift open',
                icon: Icons.check_rounded,
                tone: Tone.good,
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Expanded(
                child: FigureTile(
                  'Opening cash',
                  formatFigureOrUnknown(shift.openingCash),
                  detail: shift.openingCash == null
                      ? null
                      : formatClock(shift.openedAt),
                ),
              ),
              Expanded(
                child: FigureTile(
                  'Opening wallet',
                  wallet == null
                      ? 'Unknown'
                      : isHidden
                      ? 'Hidden'
                      : formatFigure(wallet.minor),
                  detail: wallet == null
                      ? null
                      : '${wallet.source == BalanceSource.lastSms ? 'SMS' : 'Typed'} '
                            '${formatWhen(wallet.at, now)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final cashOut = ElevatedButton.icon(
      onPressed: () => showCashOutSheet(context),
      icon: const Icon(Icons.south_east_rounded, size: 20),
      label: const Text('Record Cash Out', textAlign: TextAlign.center),
    );
    final movement = OutlinedButton.icon(
      onPressed: () => showMovementSheet(context),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      icon: const Icon(Icons.add_rounded, size: 21),
      label: const Text('Movement'),
    );
    final buttons = LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 320
          ? Column(spacing: 10, children: [cashOut, movement])
          : Row(
              spacing: 10,
              children: [
                Expanded(flex: 7, child: cashOut),
                Expanded(flex: 5, child: movement),
              ],
            ),
    );

    final unresolved = sums.unresolved
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return [
      TwoPane(
        first: [
          status,
          buttons,
          ShiftTotals(
            title: isSameHarareDay(shift.openedAt, now)
                ? 'Today'
                : 'This shift',
            sums: sums,
          ),
        ],
        second: [
          if (unresolved.isNotEmpty)
            Panel(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Column(
                children: [
                  SectionTitle(
                    'To review',
                    trailing: TextButton(
                      onPressed: onReview,
                      child: const Text('Review'),
                    ),
                  ),
                  for (final (i, e) in unresolved.take(3).indexed)
                    EntryRow(
                      entry: e,
                      isLast: i == 2 || i == unresolved.length - 1,
                      onTap: () => openTransaction(context, e.id),
                    ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => openCloseShift(context),
            icon: const Icon(Icons.lock_outline_rounded, size: 20),
            label: const Text('Close shift'),
          ),
        ],
      ),
    ];
  }
}
