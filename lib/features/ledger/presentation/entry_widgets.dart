import 'package:flutter/material.dart' hide Flow;

import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../shortcode/domain/saved_target.dart';
import '../domain/ledger_entry.dart';

extension EntryStatusStyle on EntryStatus {
  Tone get tone => switch (this) {
    EntryStatus.confirmed => Tone.good,
    EntryStatus.manual => Tone.good,
    EntryStatus.awaiting || EntryStatus.unmatched => Tone.warning,
    EntryStatus.notCompleted => Tone.neutral,
    _ => Tone.danger,
  };

  IconData get icon => switch (this) {
    EntryStatus.confirmed => Icons.check_rounded,
    EntryStatus.manual => Icons.edit_rounded,
    EntryStatus.awaiting => Icons.schedule_rounded,
    EntryStatus.reversed => Icons.undo_rounded,
    EntryStatus.notCompleted => Icons.close_rounded,
    _ => Icons.warning_amber_rounded,
  };
}

extension EntryText on LedgerEntry {
  String? get displayNumber => number == null
      ? null
      : formatTargetValue(
          number!.length == 10 ? TargetType.phone : TargetType.agentCode,
          number!,
        );

  /// The person or agent, when there is one.
  String? get who => name ?? displayNumber;

  String get title =>
      status == EntryStatus.unmatched ? kind.label : who ?? kind.label;

  String get timeLine {
    final time = formatClock(occurredAt);
    return switch (this) {
      _ when status == EntryStatus.unmatched && kind == EntryKind.cashOut =>
        'SMS $time · check records',
      _ when status == EntryStatus.unmatched => 'SMS $time · no dial matched',
      _ when status == EntryStatus.awaiting => '${kind.label} · dialled $time',
      _ when who == null && source == EntrySource.manual =>
        reference == null ? time : '$time · $reference',
      _ when who == null => time,
      _ => '${kind.label} · $time',
    };
  }

  /// `−` for cash leaving the drawer and `+` for float arriving.
  String get signedAmount {
    if (amountMinor == null) return '—';
    final sign = switch ((cash, wallet)) {
      (Flow.out, _) => '−',
      (Flow.none, Flow.into) => '+',
      _ => '',
    };
    return '$sign${formatFigure(amountMinor!, currency)}';
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});

  final EntryStatus status;

  @override
  Widget build(BuildContext context) =>
      StatusPill(status.label, icon: status.icon, tone: status.tone);
}

/// Status as plain text with an icon, for rows.
class StatusText extends StatelessWidget {
  const StatusText(this.status, {super.key});

  final EntryStatus status;

  @override
  Widget build(BuildContext context) {
    final color = status.tone == Tone.good
        ? context.palette.muted
        : toneColors(context, status.tone).$2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(status.icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            status.label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class EntryRow extends StatelessWidget {
  const EntryRow({
    required this.entry,
    required this.onTap,
    this.isLast = false,
    super.key,
  });

  final LedgerEntry entry;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (background, foreground) = toneColors(context, entry.status.tone);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: isLast ? null : Border(bottom: BorderSide(color: p.line)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                entry.status.tone == Tone.good
                    ? entry.kind.icon
                    : entry.status.icon,
                size: 20,
                color: foreground,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    flex: 7,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        Text(
                          entry.timeLine,
                          style: TextStyle(color: p.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          entry.signedAmount,
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        StatusText(entry.status),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension EntryKindIcon on EntryKind {
  IconData get icon =>
      method?.icon ??
      switch (this) {
        EntryKind.cashOut => Icons.south_east_rounded,
        EntryKind.floatFunding => Icons.add_card_rounded,
        EntryKind.bankDeposit => Icons.account_balance_rounded,
        EntryKind.commission ||
        EntryKind.commissionBalance => Icons.percent_rounded,
        EntryKind.reversal => Icons.undo_rounded,
        _ => Icons.receipt_long_rounded,
      };
}

/// Shown when records could not be read or written.
class StorageNotice extends StatelessWidget {
  const StorageNotice({
    required this.loadFailed,
    required this.saveFailed,
    super.key,
  });

  final bool loadFailed;
  final bool saveFailed;

  @override
  Widget build(BuildContext context) {
    return Notice(
      saveFailed
          ? 'New records aren’t being saved. Check your phone’s storage.'
          : 'Some records couldn’t be opened.',
      tone: Tone.danger,
    );
  }
}
