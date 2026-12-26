import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/ledger_entry.dart';
import 'entry_widgets.dart';

/// Lets a person say which record an unmatched SMS belongs to.
Future<void> showReviewMatchSheet(
  BuildContext context,
  LedgerEntry unmatched,
) async {
  final ledger = AppScope.read(context).ledger;
  final navigator = Navigator.of(context, rootNavigator: true);
  final candidates = ledger.candidatesFor(unmatched);
  final now = ledger.now();
  LedgerEntry? chosen;
  final match = await showAppSheet<LedgerEntry>(
    context,
    title: unmatched.kind == EntryKind.cashOut
        ? 'Which Cash Out?'
        : 'Which dial was it?',
    subtitle: [
      '${formatMoney(unmatched.amountMinor!, unmatched.currency)} '
          '${unmatched.kind.label}',
      formatWhen(unmatched.occurredAt, now),
      ?unmatched.reference,
    ].join(' · '),
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          for (final record in candidates)
            ChoiceTile(
              title:
                  '${record.source == EntrySource.dial ? 'Dialled' : 'Recorded'} '
                  '${formatWhen(record.occurredAt, now)}',
              detail: record.displayNumber,
              trailing: formatFigure(record.amountMinor!, record.currency),
              isSelected: record == chosen,
              onTap: () => setState(() => chosen = record),
            ),
          ElevatedButton.icon(
            onPressed: chosen == null
                ? null
                : () => Navigator.pop(context, chosen),
            icon: const Icon(Icons.check_rounded, size: 21),
            label: Text(
              chosen == null
                  ? 'Match'
                  : 'Match ${formatClock(chosen!.occurredAt)}',
            ),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('None of these'),
          ),
        ],
      ),
    ),
  );
  if (match == null) return;
  final wasOpen = navigator.canPop();
  await ledger.matchUnmatched(unmatched.id, match.id);
  // The unmatched record is now part of the chosen record.
  if (wasOpen && navigator.mounted) navigator.pop();
}
