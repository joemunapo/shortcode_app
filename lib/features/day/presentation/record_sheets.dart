import 'package:flutter/material.dart' hide Flow;

import '../../../core/app_scope.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../ledger/domain/ledger_entry.dart';
import 'day_widgets.dart';

Future<void> showCashOutSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Record Cash Out',
  subtitle: 'For your records. It doesn’t dial.',
  builder: (_) => const _CashOutForm(),
);

Future<void> showMovementSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Movement',
  builder: (_) => const _MovementForm(),
);

/// Saves one record, then closes the sheet.
mixin _RecordForm<T extends StatefulWidget> on State<T> {
  final amount = TextEditingController();
  String? amountProblem;
  bool isSaving = false;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Widget amountField() => FormFieldBox(
    controller: amount,
    label: 'Amount',
    hint: '20',
    isMoney: true,
    autofocus: true,
    error: amountProblem,
    onChanged: (_) => setState(() => amountProblem = null),
  );

  Future<void> save(Future<void> Function(int minor) record) async {
    if (isSaving) return;
    final minor = parseMinor(amount.text);
    if (minor == null || minor == 0) {
      setState(() => amountProblem = amountError);
      return;
    }
    setState(() => isSaving = true);
    final navigator = Navigator.of(context);
    await record(minor);
    if (navigator.mounted) navigator.pop();
  }
}

class _CashOutForm extends StatefulWidget {
  const _CashOutForm();

  @override
  State<_CashOutForm> createState() => _CashOutFormState();
}

class _CashOutFormState extends State<_CashOutForm> with _RecordForm {
  final _reference = TextEditingController();
  bool _sawSms = false;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = AppScope.read(context).ledger;
    final isUsed = ledger.withReference(_reference.text) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        amountField(),
        FormFieldBox(
          controller: _reference,
          label: 'Reference (optional)',
          hint: 'CO-1234',
          maxLength: 40,
          textCapitalization: TextCapitalization.characters,
          error: isUsed ? 'This reference is already saved.' : null,
          onChanged: (_) => setState(() {}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'I saw the EcoCash SMS',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          value: _sawSms,
          onChanged: (on) => setState(() => _sawSms = on),
        ),
        ElevatedButton.icon(
          onPressed: isSaving || isUsed
              ? null
              : () => save(
                  (minor) => ledger.recordCashOut(
                    amountMinor: minor,
                    reference: _reference.text,
                    checkedInEcoCash: _sawSms,
                  ),
                ),
          icon: const Icon(Icons.check_rounded, size: 21),
          label: const Text('Save Cash Out'),
        ),
      ],
    );
  }
}

enum _Effect {
  walletIn('Wallet in'),
  walletOut('Wallet out'),
  cashIn('Cash in'),
  cashOut('Cash out');

  const _Effect(this.label);

  final String label;

  _Effect get opposite => switch (this) {
    walletIn => walletOut,
    walletOut => walletIn,
    cashIn => cashOut,
    cashOut => cashIn,
  };

  static _Effect usual(EntryKind kind) => switch (kind) {
    EntryKind.agentToAgent || EntryKind.fee => walletOut,
    EntryKind.bankDeposit || EntryKind.expense => cashOut,
    _ => walletIn,
  };
}

class _MovementForm extends StatefulWidget {
  const _MovementForm();

  @override
  State<_MovementForm> createState() => _MovementFormState();
}

class _MovementFormState extends State<_MovementForm> with _RecordForm {
  EntryKind _kind = EntryKind.floatFunding;
  Set<_Effect> _effects = {_Effect.walletIn};

  /// Cash and wallet can both move, but each only one way.
  void _toggle(_Effect effect) => setState(() {
    final next = {..._effects};
    if (!next.remove(effect)) {
      next
        ..remove(effect.opposite)
        ..add(effect);
    }
    if (next.isNotEmpty) _effects = next;
  });

  Flow _flow(_Effect into, _Effect out) => _effects.contains(into)
      ? Flow.into
      : _effects.contains(out)
      ? Flow.out
      : Flow.none;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in EntryKind.movements)
              ChoicePill(
                label: kind.label,
                isSelected: kind == _kind,
                onTap: () => setState(() {
                  _kind = kind;
                  _effects = {_Effect.usual(kind)};
                }),
              ),
          ],
        ),
        amountField(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(
              'Affects',
              style: TextStyle(
                color: context.palette.ink,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            SegmentedChoice<_Effect>(
              options: {for (final e in _Effect.values) e: e.label},
              isSelected: _effects.contains,
              onChanged: _toggle,
            ),
          ],
        ),
        ElevatedButton.icon(
          onPressed: isSaving
              ? null
              : () => save(
                  (minor) => AppScope.read(context).ledger.recordMovement(
                    kind: _kind,
                    amountMinor: minor,
                    cash: _flow(_Effect.cashIn, _Effect.cashOut),
                    wallet: _flow(_Effect.walletIn, _Effect.walletOut),
                  ),
                ),
          icon: const Icon(Icons.check_rounded, size: 21),
          label: const Text('Save movement'),
        ),
      ],
    );
  }
}
