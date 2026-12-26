import 'package:flutter/material.dart' hide Flow;

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../domain/ledger_entry.dart';
import 'balance_chart.dart';
import 'import_page.dart';
import 'transaction_page.dart' show BigMoney;

Future<void> openBalanceHistory(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => const BalanceHistoryPage()));

enum _Period {
  today('Today', 1),
  week('7 days', 7),
  month('30 days', 30);

  const _Period(this.label, this.days);

  final String label;
  final int days;
}

class BalanceHistoryPage extends StatefulWidget {
  const BalanceHistoryPage({super.key});

  @override
  State<BalanceHistoryPage> createState() => _BalanceHistoryPageState();
}

class _BalanceHistoryPageState extends State<BalanceHistoryPage> {
  _Period _period = _Period.today;
  Currency _currency = Currency.usd;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return LockGate(
      child: PageScaffold(
        title: 'Balance history',
        maxWidth: AppLayout.maxWideWidth,
        children: services.lock.isBalanceHidden
            ? [
                const SizedBox(height: 40),
                Center(
                  child: SizedBox(
                    width: 320,
                    child: EmptyState(
                      icon: Icons.visibility_off_outlined,
                      title: 'Balance hidden',
                      action: 'Show',
                      onAction: services.lock.showBalance,
                    ),
                  ),
                ),
              ]
            : _content(services),
      ),
    );
  }

  List<Widget> _content(AppServices services) {
    final ledger = services.ledger;
    final now = ledger.now();
    final since = startOfHarareDay(
      now,
    ).subtract(Duration(days: _period.days - 1));
    final hasZwg = ledger.balances(Currency.zwg).isNotEmpty;
    final all = ledger.balances(_currency);
    final seen = [
      for (final e in all)
        if (!e.occurredAt.isBefore(since)) e,
    ];

    var cashIn = 0, cashInConfirmed = 0, cashInManual = 0;
    var cashOut = 0, cashOutConfirmed = 0, cashOutManual = 0;
    var floatIn = 0, commission = 0;
    for (final e in ledger.entries) {
      if (!e.counts ||
          e.currency != _currency ||
          e.occurredAt.isBefore(since)) {
        continue;
      }
      commission += e.commissionMinor ?? 0;
      if (e.kind == EntryKind.cashIn) {
        cashIn += e.amountMinor!;
        e.status == EntryStatus.confirmed ? cashInConfirmed++ : cashInManual++;
      }
      if (e.kind == EntryKind.cashOut) {
        cashOut += e.amountMinor!;
        e.status == EntryStatus.confirmed
            ? cashOutConfirmed++
            : cashOutManual++;
      }
      if (e.kind == EntryKind.floatFunding && e.wallet == Flow.into) {
        floatIn += e.amountMinor!;
      }
    }

    final p = context.palette;
    return [
      if (hasZwg)
        SegmentedChoice<Currency>(
          options: {for (final c in Currency.values) c: c.code},
          isSelected: (c) => c == _currency,
          onChanged: (c) => setState(() => _currency = c),
        ),
      SegmentedChoice<_Period>(
        options: {for (final period in _Period.values) period: period.label},
        isSelected: (period) => period == _period,
        onChanged: (period) => setState(() => _period = period),
      ),
      if (all.isEmpty)
        Panel(
          child: EmptyState(
            icon: Icons.bar_chart_rounded,
            title: 'No balance yet',
            action: 'Import SMS',
            onAction: () => openImport(context),
          ),
        )
      else
        TwoPane(
          first: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Last SMS balance · ${formatWhen(all.last.occurredAt, now)}',
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  BigMoney(all.last.walletBalanceMinor!, _currency, size: 36),
                  const SizedBox(height: 14),
                  if (seen.isEmpty)
                    Text(
                      'No balances in this period.',
                      style: TextStyle(color: p.muted, fontSize: 15),
                    )
                  else ...[
                    BalanceChart(
                      points: [
                        for (final e in seen)
                          BalancePoint(e.occurredAt, e.walletBalanceMinor!),
                      ],
                      height: 210,
                      color: p.accent,
                      ringColor: p.panel,
                      axisColor: p.muted,
                      gridColor: p.line,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Each dot is one SMS balance.',
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ],
          second: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  SectionTitle(_period.label),
                  if (seen.isNotEmpty) ..._extremes(seen, now),
                  _pair(
                    FigureTile(
                      'Cash In',
                      formatFigure(cashIn, _currency),
                      detail: countLine(cashInConfirmed, cashInManual),
                    ),
                    FigureTile(
                      'Cash Out',
                      formatFigure(cashOut, _currency),
                      detail: countLine(cashOutConfirmed, cashOutManual),
                    ),
                  ),
                  _pair(
                    FigureTile(
                      'Float received',
                      formatFigure(floatIn, _currency),
                      detail: 'Not earnings',
                    ),
                    FigureTile(
                      'Commission',
                      formatFigure(commission, _currency),
                      detail: 'Not profit',
                    ),
                  ),
                ],
              ),
            ),
            if (_currency == Currency.usd) const LowFloatPanel(),
          ],
        ),
    ];
  }

  List<Widget> _extremes(List<LedgerEntry> seen, DateTime now) {
    final sorted = [...seen]
      ..sort((a, b) => a.walletBalanceMinor!.compareTo(b.walletBalanceMinor!));
    FigureTile tile(String label, LedgerEntry e) => FigureTile(
      label,
      formatFigure(e.walletBalanceMinor!, _currency),
      detail: formatWhen(e.occurredAt, now),
    );
    return [
      _pair(tile('First', seen.first), tile('Last', seen.last)),
      _pair(tile('Highest', sorted.last), tile('Lowest', sorted.first)),
    ];
  }

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 14,
    children: [
      Expanded(child: a),
      Expanded(child: b),
    ],
  );
}

/// `4 confirmed · 1 recorded`, leaving out whatever is zero.
String countLine(int confirmed, int manual) => [
  if (confirmed > 0) '$confirmed confirmed',
  if (manual > 0) '$manual recorded',
  if (confirmed + manual == 0) 'None',
].join(' · ');

/// Checked against the last SMS balance after an import. It never runs in the
/// background.
class LowFloatPanel extends StatefulWidget {
  const LowFloatPanel({super.key});

  @override
  State<LowFloatPanel> createState() => _LowFloatPanelState();
}

class _LowFloatPanelState extends State<LowFloatPanel> {
  late final _amount = TextEditingController(
    text: AppScope.read(context).settings.lowFloatUsd?.toString() ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(int? usd) async {
    await AppScope.read(context).settings.setLowFloatUsd(usd);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    showMessage(context, usd == null ? 'Reminder off.' : 'Saved.');
  }

  @override
  Widget build(BuildContext context) {
    final isOn = AppScope.of(context).settings.lowFloatUsd != null;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          SectionTitle(
            'Low float reminder',
            trailing: isOn
                ? TextButton(
                    onPressed: () {
                      _amount.clear();
                      _save(null);
                    },
                    child: const Text('Turn off'),
                  )
                : null,
          ),
          FormFieldBox(
            controller: _amount,
            label: 'Remind me below',
            hint: '100',
            isMoney: true,
            keyboardType: TextInputType.number,
            error: _error,
            onChanged: (_) => setState(() => _error = null),
          ),
          OutlinedButton(
            onPressed: () {
              final usd = int.tryParse(_amount.text.trim());
              if (usd == null || usd < 1 || usd > 999999) {
                setState(() => _error = 'Enter whole dollars.');
              } else {
                _save(usd);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
