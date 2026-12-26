import 'package:flutter/material.dart' hide Flow;

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../domain/ledger_entry.dart';
import 'entry_widgets.dart';
import 'import_page.dart';
import 'receipt_page.dart';
import 'review_match_sheet.dart';

Future<void> openTransaction(BuildContext context, String id) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => TransactionPage(id: id)));

class TransactionPage extends StatelessWidget {
  const TransactionPage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final entry = AppScope.of(context).ledger.entry(id);
    return LockGate(
      child: PageScaffold(
        title: entry?.kind.label ?? 'Transaction',
        actions: [if (entry != null) TransactionMenu(entry: entry)],
        children: [
          if (entry == null)
            const Notice('This record was removed.', tone: Tone.neutral)
          else
            TransactionDetails(entry: entry),
        ],
      ),
    );
  }
}

enum _Action { reversed, disputed, restore, retryWaiting, drawer, delete }

/// Corrections, kept out of the way of the main buttons.
class TransactionMenu extends StatelessWidget {
  const TransactionMenu({required this.entry, super.key});

  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final status = entry.status;
    final actions = {
      if (status.counts) _Action.reversed: 'Mark as reversed',
      if (status.counts) _Action.disputed: 'Mark as disputed',
      if (entry.previousStatus != null)
        _Action.restore: status == EntryStatus.reversed
            ? 'Not reversed'
            : 'Not disputed',
      if (status == EntryStatus.notCompleted)
        _Action.retryWaiting: 'Not failed',
      if (entry.kind.method != null && entry.amountMinor != null)
        _Action.drawer: 'Change drawer cash',
      if (status == EntryStatus.needsReview) _Action.delete: 'Delete',
    };
    if (actions.isEmpty) return const SizedBox(width: 8);
    return PopupMenuButton<_Action>(
      tooltip: 'More',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (action) => _run(context, action),
      itemBuilder: (_) => [
        for (final MapEntry(:key, :value) in actions.entries)
          PopupMenuItem(value: key, child: Text(value)),
      ],
    );
  }

  Future<void> _run(BuildContext context, _Action action) async {
    final ledger = AppScope.read(context).ledger;
    switch (action) {
      case _Action.reversed:
        await ledger.markReversed(entry.id);
      case _Action.disputed:
        await ledger.markDisputed(entry.id);
      case _Action.restore:
        await ledger.restore(entry.id);
      case _Action.retryWaiting:
        await ledger.markAwaiting(entry.id);
      case _Action.drawer:
        final cash = await showAppSheet<Flow>(
          context,
          title: 'Drawer cash',
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final flow in const [Flow.into, Flow.out, Flow.none])
                ChoiceTile(
                  title: _cashLabel(flow),
                  isSelected: entry.cash == flow,
                  onTap: () => Navigator.pop(context, flow),
                ),
            ],
          ),
        );
        if (cash != null) await ledger.setCashFlow(entry.id, cash);
      case _Action.delete:
        final agreed = await confirmAction(
          context,
          title: 'Delete this record?',
          message: 'This can’t be undone.',
          action: 'Delete',
        );
        if (agreed) await ledger.remove(entry.id);
    }
  }
}

String _cashLabel(Flow flow) => switch (flow) {
  Flow.into => 'Cash in',
  Flow.out => 'Cash out',
  Flow.none => 'No cash',
};

class TransactionDetails extends StatelessWidget {
  const TransactionDetails({required this.entry, super.key});

  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final services = AppScope.of(context);
    final ledger = services.ledger;
    final isHidden = services.lock.isBalanceHidden;
    final isWaiting = entry.status == EntryStatus.awaiting;
    final facts = <(String, String, String?)>[
      if (!isWaiting)
        (
          'Date',
          '${formatDate(entry.occurredAt)}, ${formatClock(entry.occurredAt)}',
          switch (entry.timeSource) {
            TimeSource.imported => 'When imported',
            TimeSource.received => 'When the SMS arrived',
            _ => null,
          },
        ),
      if (entry.reference != null) ('Reference', entry.reference!, null),
      if (entry.displayNumber != null && !isWaiting)
        ('Number', entry.displayNumber!, null),
      if (entry.sender != null) ('Sender', entry.sender!, null),
      if (entry.kind.method != null && !isWaiting)
        ('Drawer', _cashLabel(entry.cash), null),
      if (!isWaiting) ('Source', (entry.smsSource ?? entry.source).label, null),
      if (entry.checkedInEcoCash) ('EcoCash SMS', 'Seen', null),
    ];
    final private = <(String, String)>[
      if (entry.commissionMinor != null)
        ('Commission', formatMoney(entry.commissionMinor!, entry.currency)),
      if (entry.commissionBalanceMinor != null)
        (
          'Commission balance',
          formatMoney(entry.commissionBalanceMinor!, entry.currency),
        ),
      if (entry.walletBalanceMinor != null)
        (
          'Balance after',
          formatMoney(entry.walletBalanceMinor!, entry.currency),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBadge(entry.status),
            if (entry.amountMinor != null) ...[
              const SizedBox(height: 10),
              BigMoney(entry.amountMinor!, entry.currency),
            ],
            if (entry.who != null)
              Text(
                '${entry.wallet == Flow.into ? 'from' : 'to'} ${entry.who}',
                style: TextStyle(color: p.muted, fontSize: 15),
              ),
          ],
        ),
        if (entry.reviewReason != null)
          Notice(entry.reviewReason!.label, tone: Tone.danger),
        if (isWaiting) ...[
          const Notice(
            'Check for the EcoCash SMS first.',
            title: 'Don’t dial again yet.',
          ),
          Panel(
            child: Column(
              spacing: 14,
              children: [
                _Step(
                  title: 'Dialled',
                  detail: formatWhen(entry.occurredAt, ledger.now()),
                  isDone: true,
                ),
                const _Step(
                  title: 'EcoCash SMS',
                  detail: 'Not imported yet',
                  isDone: false,
                ),
              ],
            ),
          ),
        ],
        ..._buttons(context),
        if (facts.isNotEmpty)
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final (i, (label, value, detail)) in facts.indexed)
                  FigureRow(
                    label,
                    value,
                    detail: detail,
                    isLast: i == facts.length - 1,
                  ),
              ],
            ),
          ),
        if (private.isNotEmpty)
          Panel(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 18, color: p.accent),
                    const SizedBox(width: 8),
                    const Expanded(child: SectionTitle('Only you see this')),
                  ],
                ),
                for (final (i, (label, value)) in private.indexed)
                  FigureRow(
                    label,
                    isHidden ? 'Hidden' : value,
                    isLast: i == private.length - 1,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _buttons(BuildContext context) {
    final services = AppScope.read(context);
    final ledger = services.ledger;
    final method = entry.kind.method;
    switch (entry.status) {
      case EntryStatus.awaiting:
        return [
          ElevatedButton.icon(
            onPressed: () => openImport(context),
            icon: const Icon(Icons.move_to_inbox_rounded, size: 21),
            label: const Text('Import SMS'),
          ),
          OutlinedButton(
            onPressed: () => ledger.markNotCompleted(entry.id),
            child: const Text('Mark as failed'),
          ),
        ];
      case EntryStatus.unmatched:
        final candidates = ledger.candidatesFor(entry);
        final cashOut = entry.kind == EntryKind.cashOut;
        return [
          Text(
            cashOut
                ? 'Check for a recorded Cash Out before adding this SMS to totals.'
                : candidates.isEmpty
                ? 'No matching dial here. Check the payment before adding it to totals.'
                : 'Choose the matching dial. This SMS is outside your totals.',
          ),
          if (candidates.isNotEmpty)
            ElevatedButton.icon(
              onPressed: () => showReviewMatchSheet(context, entry),
              icon: const Icon(Icons.link_rounded, size: 21),
              label: Text(cashOut ? 'Match a record' : 'Match a dial'),
            ),
          OutlinedButton(
            onPressed: () => ledger.acceptUnmatched(entry.id),
            child: const Text('Add to totals'),
          ),
        ];
      case EntryStatus.needsReview:
        return [
          OutlinedButton(
            onPressed: () => openImport(context),
            child: const Text('Import again'),
          ),
        ];
      case _:
        return [
          if (entry.canShareProof)
            ElevatedButton.icon(
              onPressed: () => openReceipt(context, entry.id),
              icon: const Icon(Icons.ios_share_rounded, size: 21),
              label: const Text('Share proof'),
            ),
          if (method != null && entry.number != null)
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(
                  context,
                  rootNavigator: true,
                ).popUntil((route) => route.isFirst);
                services.repeatRequest.value = RepeatRequest(
                  method,
                  entry.number!,
                );
              },
              icon: const Icon(Icons.repeat_rounded, size: 20),
              label: const Text('Repeat'),
            ),
        ];
    }
  }
}

/// `USD 25.00` with the currency small.
class BigMoney extends StatelessWidget {
  const BigMoney(this.minor, this.currency, {this.size = 40, super.key});

  final int minor;
  final Currency currency;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${currency.code} ',
              style: TextStyle(
                color: p.muted,
                fontSize: size * 0.4,
                letterSpacing: 0,
              ),
            ),
            TextSpan(text: formatMinor(minor)),
          ],
        ),
        style: TextStyle(
          color: p.ink,
          fontSize: size,
          height: 1.2,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
          fontFeatures: tabularFigures,
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.title,
    required this.detail,
    required this.isDone,
  });

  final String title;
  final String detail;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = toneColors(
      context,
      isDone ? Tone.good : Tone.warning,
    );
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: background,
            child: Icon(
              isDone ? Icons.check_rounded : Icons.schedule_rounded,
              size: 16,
              color: foreground,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  detail,
                  style: TextStyle(color: context.palette.muted, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
