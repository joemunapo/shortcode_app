import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import 'automatic_import_setup.dart';
import 'balance_chart.dart';

/// One line with the last balance seen in an SMS. It opens in place, and
/// nothing on it is needed to dial.
class BalanceStrip extends StatefulWidget {
  const BalanceStrip({
    required this.onImport,
    required this.onOpenHistory,
    super.key,
  });

  final VoidCallback onImport;
  final VoidCallback onOpenHistory;

  @override
  State<BalanceStrip> createState() => _BalanceStripState();
}

class _BalanceStripState extends State<BalanceStrip> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final last = services.ledger.lastBalance;
    final sync = services.automatic;
    final showSetup =
        sync != null &&
        !sync.enabled &&
        services.ledger.isLoaded &&
        !services.ledger.loadFailed &&
        services.settings.showImportSetup;

    final Widget child;
    if (last == null && showSetup) {
      child = const AutomaticImportSetup();
    } else if (last == null && sync?.enabled == true) {
      child = _line(
        const [TextSpan(text: 'Automatic import on')],
        ' · Waiting for SMS',
        Icons.mark_email_read_outlined,
        widget.onImport,
      );
    } else if (last == null) {
      child = _line(
        const [TextSpan(text: 'No balance yet')],
        ' · Import SMS',
        Icons.chevron_right_rounded,
        widget.onImport,
        isQuiet: true,
      );
    } else if (services.lock.isBalanceHidden) {
      child = _line(
        const [TextSpan(text: 'Balance hidden')],
        ' · Show',
        Icons.visibility_outlined,
        services.lock.showBalance,
        isQuiet: true,
      );
    } else {
      final now = services.ledger.now();
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line(
            [
              const TextSpan(text: 'Balance '),
              TextSpan(
                text: formatMoney(last.walletBalanceMinor!),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
            ' · SMS ${formatWhen(last.occurredAt, now)}',
            _isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            () => setState(() => _isOpen = !_isOpen),
            isExpanded: _isOpen,
          ),
          if (_isOpen) _details(services),
          if (showSetup) const AutomaticImportSetup(),
        ],
      );
    }

    final p = context.palette;
    return Semantics(
      container: true,
      label: last == null ? null : 'Last SMS balance',
      child: Material(
        color: p.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.cardLine),
        ),
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          alignment: Alignment.topCenter,
          child: child,
        ),
      ),
    );
  }

  Widget _line(
    List<InlineSpan> main,
    String quiet,
    IconData icon,
    VoidCallback onTap, {
    bool isQuiet = false,
    bool? isExpanded,
  }) {
    return Semantics(
      button: true,
      expanded: isExpanded,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isQuiet ? AppPalette.onCardMuted : AppPalette.lime,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        ...main,
                        TextSpan(
                          text: quiet,
                          style: const TextStyle(
                            color: AppPalette.onCardMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      color: isQuiet
                          ? AppPalette.onCardMuted
                          : AppPalette.onCard,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(icon, size: 22, color: AppPalette.onCardMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(AppServices services) {
    final seen = services.ledger.balances(Currency.usd);
    final day = seen.last.occurredAt;
    final points = [
      for (final e in seen)
        if (isSameHarareDay(e.occurredAt, day))
          BalancePoint(e.occurredAt, e.walletBalanceMinor!),
    ];
    final values = [for (final point in points) point.minor]..sort();
    const quiet = TextStyle(color: AppPalette.onCardMuted, fontSize: 12);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (points.length > 1)
            BalanceChart(
              points: points,
              height: 74,
              color: AppPalette.lime,
              ringColor: context.palette.card,
            ),
          const SizedBox(height: 2),
          Text(
            'High ${formatMinor(values.last)} · Low ${formatMinor(values.first)}',
            style: quiet,
          ),
          Wrap(
            spacing: 6,
            children: [
              TextButton.icon(
                onPressed: widget.onOpenHistory,
                style: TextButton.styleFrom(
                  foregroundColor: AppPalette.lime,
                  padding: const EdgeInsets.only(right: 10),
                ),
                icon: const Icon(Icons.bar_chart_rounded, size: 19),
                label: const Text('Balance history'),
              ),
              TextButton.icon(
                onPressed: () {
                  _isOpen = false;
                  services.lock.hideBalance();
                },
                style: TextButton.styleFrom(
                  foregroundColor: AppPalette.onCardMuted,
                ),
                icon: const Icon(Icons.visibility_off_outlined, size: 19),
                label: const Text('Hide'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
