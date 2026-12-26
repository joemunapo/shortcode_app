import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../domain/shift.dart';
import 'day_widgets.dart';

Future<void> openOpenShift(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => const LockGate(child: OpenShiftPage()),
      ),
    );

class OpenShiftPage extends StatefulWidget {
  const OpenShiftPage({super.key});

  @override
  State<OpenShiftPage> createState() => _OpenShiftPageState();
}

class _OpenShiftPageState extends State<OpenShiftPage> {
  late final AppServices _services = AppScope.read(context);
  late final _shop = TextEditingController(text: _services.settings.shop);
  late final _cashier = TextEditingController(text: _services.settings.cashier);
  final _cash = TextEditingController();
  final _wallet = TextEditingController();
  late final _last = _services.ledger.lastBalance;
  late bool _fromSms = _last != null && !_services.lock.isBalanceHidden;
  String? _cashError, _walletError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (_fromSms) _fillFromSms();
  }

  @override
  void dispose() {
    for (final c in [_shop, _cashier, _cash, _wallet]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillFromSms() => _wallet.text = formatMinor(_last!.walletBalanceMinor!);

  Future<void> _start() async {
    if (_isSaving) return;
    final cash = parseMinor(_cash.text);
    final wallet = parseMinor(_wallet.text);
    // Left empty means unknown. Anything else must be an amount.
    setState(() {
      _cashError = cash == null && _cash.text.trim().isNotEmpty
          ? amountError
          : null;
      _walletError = wallet == null && _wallet.text.trim().isNotEmpty
          ? amountError
          : null;
    });
    if (_cashError != null || _walletError != null) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    await _services.settings.setShopAndCashier(_shop.text, _cashier.text);
    await _services.ledger.startShift(
      shop: _shop.text.trim(),
      cashier: _cashier.text.trim(),
      openingCash: cash,
      openingWallet: wallet == null
          ? null
          : _fromSms
          ? WalletReading(wallet, BalanceSource.lastSms, _last!.occurredAt)
          : WalletReading(
              wallet,
              BalanceSource.checked,
              _services.ledger.now(),
            ),
    );
    if (navigator.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final now = _services.ledger.now();
    return PageScaffold(
      title: 'Open shift',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: FormFieldBox(
                controller: _shop,
                label: 'Shop',
                hint: 'Main Shop',
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
              ),
            ),
            Expanded(
              child: FormFieldBox(
                controller: _cashier,
                label: 'Cashier',
                hint: 'T.M.',
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
              ),
            ),
          ],
        ),
        Text(
          '${formatDay(now)} ${toHarareWallClock(now).year} · USD',
          style: TextStyle(color: context.palette.muted, fontSize: 14),
        ),
        FormFieldBox(
          controller: _cash,
          label: 'Cash in drawer',
          hint: '120.00',
          isMoney: true,
          autofocus: true,
          error: _cashError,
          onChanged: (_) => setState(() => _cashError = null),
        ),
        FormFieldBox(
          controller: _wallet,
          label: 'Wallet balance',
          hint: '500.00',
          isMoney: true,
          error: _walletError,
          onChanged: (_) => setState(() {
            _fromSms = false;
            _walletError = null;
          }),
        ),
        if (_last != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: ChoiceTile(
                  title: 'From SMS',
                  detail: formatWhen(_last.occurredAt, now),
                  isSelected: _fromSms,
                  onTap: () => setState(() {
                    _fromSms = true;
                    _walletError = null;
                    _fillFromSms();
                  }),
                ),
              ),
              Expanded(
                child: ChoiceTile(
                  title: 'Type it',
                  detail: 'From EcoCash',
                  isSelected: !_fromSms,
                  onTap: () => setState(() {
                    if (_fromSms) _wallet.clear();
                    _fromSms = false;
                  }),
                ),
              ),
            ],
          ),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _start,
          icon: const Icon(Icons.check_rounded, size: 21),
          label: const Text('Start shift'),
        ),
      ],
    );
  }
}
