import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/share_document.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../domain/day_report.dart';
import '../domain/report_document.dart';
import 'day_widgets.dart';

Future<void> openReport(BuildContext context, String shiftId) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => ReportPage(shiftId: shiftId)));

Future<void> openReports(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => const ReportsPage()));

/// Closed shifts, newest first.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final closed = [
      for (final s in AppScope.of(context).ledger.shifts.reversed)
        if (!s.isOpen) s,
    ];
    final p = context.palette;
    return LockGate(
      child: PageScaffold(
        title: 'Reports',
        children: [
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, shift) in closed.indexed) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    minTileHeight: 64,
                    title: Text(
                      formatDay(shift.openedAt),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${formatClock(shift.openedAt)}–'
                      '${formatClock(shift.closedAt!)}',
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                    trailing: ReconciledPill(
                      isReconciled: shift.revisions.last.isReconciled,
                    ),
                    onTap: () => openReport(context, shift.id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ReportPage extends StatefulWidget {
  const ReportPage({required this.shiftId, super.key});

  final String shiftId;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  /// Null shows the latest revision.
  int? _number;

  @override
  Widget build(BuildContext context) {
    final ledger = AppScope.of(context).ledger;
    final shift = ledger.shift(widget.shiftId);
    if (shift == null || shift.revisions.isEmpty) {
      return const LockGate(
        child: PageScaffold(
          title: 'End-of-day report',
          children: [Notice('This report was removed.', tone: Tone.neutral)],
        ),
      );
    }
    final revisions = shift.revisions;
    final latest = revisions.last;
    final shown =
        revisions.where((r) => r.number == _number).firstOrNull ?? latest;
    final document = reportDocument(shown);

    return LockGate(
      child: PageScaffold(
        title: 'End-of-day report',
        children: [
          if (revisions.length > 1) ...[
            if (shown == latest) ...[
              const Notice('This day changed after closing.'),
              _changes(latest, revisions[revisions.length - 2]),
            ],
            for (final r in revisions.reversed)
              ChoiceTile(
                title: 'Revision ${r.number} · ${formatClock(r.createdAt)}',
                detail: [
                  r.isReconciled ? 'Reconciled' : 'Provisional',
                  if (r.sharedAt != null) 'Shared ${formatClock(r.sharedAt!)}',
                ].join(' · '),
                isSelected: r == shown,
                onTap: () => setState(() => _number = r.number),
              ),
          ],
          ShareDocumentPreview(document),
          ShareDocumentButtons(
            document: document,
            name: 'daily-report.png',
            title: 'End-of-day report',
            shareLabel: 'Share report',
            onShared: () => ledger.markReportShared(shift.id, shown.number),
          ),
          const FinePrint(
            'No customer names or numbers.',
            icon: Icons.lock_outline_rounded,
          ),
        ],
      ),
    );
  }

  Widget _changes(DayReport now, DayReport before) {
    final rows = [
      for (final (label, value, old) in [
        ('Cash In', now.cashIn, before.cashIn),
        ('Recorded Cash Out', now.cashOut, before.cashOut),
        ('Expected cash', now.expectedCash, before.expectedCash),
        ('Cash variance', now.cashVariance, before.cashVariance),
        ('Implied Cash Out', now.impliedCashOut, before.impliedCashOut),
        ('Unreconciled', now.unreconciled, before.unreconciled),
        ('Commission', now.commission, before.commission),
      ])
        if (value != old) (label, value, old),
      if (now.unresolvedCount != before.unresolvedCount)
        ('To review', now.unresolvedCount, before.unresolvedCount),
    ];
    String show(String label, int? value) => label == 'To review'
        ? records(value!)
        : value == null
        ? 'Unknown'
        : formatFigure(value);
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (final (i, (label, value, old)) in rows.indexed)
            FigureRow(
              label,
              show(label, value),
              detail: 'was ${show(label, old)}',
              isLast: i == rows.length - 1,
            ),
        ],
      ),
    );
  }
}
