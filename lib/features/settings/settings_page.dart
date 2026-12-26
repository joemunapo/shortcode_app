import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_scope.dart';
import '../../core/platform/native_phone_service.dart';
import '../../core/platform/sms_inbox.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../ledger/presentation/import_page.dart';

import '../shortcode/presentation/widgets/dial_sheets.dart';
import 'app_settings.dart';
import 'widgets/about_footer.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  DialStatus? _phone;

  AppServices get _services => AppScope.read(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPhone());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPhone();
  }

  Future<void> _checkPhone() async {
    if (!mounted) return;
    try {
      final status = await _services.phone.dialStatus();
      if (mounted) setState(() => _phone = status);
    } on PlatformException {
      // The row stays without a value.
    }
  }

  Future<void> _try(Future<void> Function() action, String failure) async {
    try {
      await action();
    } on Exception {
      if (mounted) showMessage(context, failure);
    }
  }

  bool _changingImport = false;

  Future<void> _setAutomatic(bool on) async {
    final services = _services;
    final sync = services.automatic!;
    if (_changingImport) return;
    _changingImport = true;
    try {
      if (!await services.lock.unlock() || !mounted) return;
      if (on) {
        final agreed = await confirmAction(
          context,
          title: 'Import new EcoCash messages?',
          message:
              'Android grants access to your SMS inbox. '
              'Shortcode Preview checks only new SMS from ${SmsInbox.sender} '
              'while open and when you return. It saves recognised transaction '
              'details encrypted on this phone. Message text is discarded. '
              'You can turn this off at any time.',
          action: 'Continue',
        );
        if (!agreed || !mounted || services.lock.isLocked) return;
        await sync.enable();
      } else {
        await sync.disable();
      }
      if (sync.denied && mounted) {
        showMessage(context, 'SMS permission is off.');
      }
    } finally {
      _changingImport = false;
    }
  }

  Future<void> _editLimit() async {
    final settings = _services.settings;
    final usd = await showAppSheet<int>(
      context,
      title: 'Cash In limit',
      subtitle: 'EcoCash limits still apply.',
      builder: (_) => _LimitForm(current: settings.cashInMaxUsd),
    );
    if (usd != null) await settings.setCashInMaxUsd(usd);
  }

  Future<void> _chooseSim() async {
    final sims = _phone?.sims ?? const [];
    if (sims.isEmpty) {
      await _try(_services.phone.openAppSettings, 'Couldn’t open Settings.');
      return;
    }
    final sim = await showSimSheet(
      context,
      sims: sims,
      currentId: _services.settings.simId,
    );
    if (sim != null) await _services.settings.setSim(sim.id, sim.label);
  }

  Future<void> _setAppLock(bool on) async {
    final services = _services;
    // Asking first proves that the phone can open the records again.
    try {
      if (!await services.phone.unlock()) return;
    } on PlatformException catch (error) {
      if (on || error.code != PrivacyLock.noDeviceLock) {
        if (mounted) showMessage(context, 'Set a screen lock on this phone.');
        return;
      }
    }
    services.lock.unlockedNow();
    await services.settings.setAppLock(on);
  }

  Future<void> _editShop() => showAppSheet<void>(
    context,
    title: 'Shop and cashier',
    builder: (_) => _ShopForm(settings: _services.settings),
  );

  Future<void> _chooseKeep() async {
    final services = _services;
    final current = services.settings.keepMonths;
    final months = await showAppSheet<int>(
      context,
      title: 'Keep records for',
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          for (final months in AppSettings.keepOptions)
            ChoiceTile(
              title: '$months months',
              isSelected: months == current,
              onTap: () => Navigator.pop(context, months),
            ),
        ],
      ),
    );
    if (months == null || months == current || !mounted) return;
    if (months < current) {
      if (!await services.lock.unlock() || !mounted) return;
      final agreed = await confirmAction(
        context,
        title: 'Delete older records?',
        message:
            'Records older than $months months will be deleted. '
            'This can’t be undone.',
        action: 'Delete',
      );
      if (!agreed || services.lock.isLocked) return;
    }
    await services.settings.setKeepMonths(months);
    await services.ledger.purgeOlderThan(months);
  }

  Future<void> _deleteActivity() async {
    final services = _services;
    if (!await services.lock.unlock() || !mounted) return;
    final agreed = await confirmAction(
      context,
      title: 'Delete all activity?',
      message: services.automatic?.enabled == true
          ? 'Automatic import stops. Balances, shifts and reports go too. This can’t be undone.'
          : 'Balances, shifts and reports go too. This can’t be undone.',
      action: 'Delete',
    );
    if (!agreed || services.lock.isLocked) return;
    if (services.automatic?.enabled ?? false) {
      await services.automatic!.disable();
      if (services.automatic!.enabled) {
        if (mounted) showMessage(context, 'Turn off automatic import first.');
        return;
      }
    }
    await services.ledger.deleteAll();
    if (mounted) {
      showMessage(
        context,
        services.ledger.saveFailed
            ? 'Couldn’t delete all activity.'
            : 'Deleted.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final settings = services.settings;
    final phone = _phone;
    final sims = phone?.sims ?? const <DialSim>[];
    final sim =
        sims.where((s) => s.id == settings.simId).firstOrNull ??
        (sims.length == 1 ? sims.single : null);
    final shop = [
      settings.shop,
      settings.cashier,
    ].where((name) => name.isNotEmpty).join(' · ');
    final hasLine = phone?.hasPhoneLine ?? true;

    return SafeArea(
      bottom: false,
      child: ContentList(
        topPadding: 8,
        maxWidth: AppLayout.maxWideWidth,
        children: [
          const ScreenTitle('Settings'),
          TwoPane(
            first: [
              _Group('EcoCash messages', [
                _Row(
                  icon: Icons.move_to_inbox_rounded,
                  title: 'Import SMS',
                  onTap: () => openImport(context),
                ),
                if (services.automatic case final sync?) ...[
                  _Row(
                    icon: Icons.mark_email_read_outlined,
                    title: 'Automatic import',
                    detail: sync.failed
                        ? 'Couldn’t check SMS. Open Shortcode again.'
                        : 'New SMS from ${SmsInbox.sender} only',
                    isOn: sync.enabled,
                    onSwitch: _setAutomatic,
                  ),
                  if (sync.denied)
                    _Row(
                      icon: Icons.settings_outlined,
                      title: 'SMS permission is off',
                      detail:
                          'Check Android permissions, then turn on automatic import.',
                      onTap: () => _try(
                        services.phone.openAppSettings,
                        'Couldn’t open Settings.',
                      ),
                    ),
                ],
              ]),
              _Group('Dialling', [
                _Row(
                  icon: Icons.south_west_rounded,
                  title: 'Cash In limit',
                  detail: 'USD ${settings.cashInMaxUsd}',
                  onTap: _editLimit,
                ),
                _Row(
                  icon: Icons.phone_outlined,
                  title: 'Phone permission',
                  detail: !hasLine
                      ? 'This device can’t dial'
                      : phone?.canCall ?? false
                      ? 'Allowed'
                      : 'Off',
                  onTap: () => _try(
                    services.phone.openAppSettings,
                    'Couldn’t open Settings.',
                  ),
                ),
                if (hasLine)
                  _Row(
                    icon: Icons.sim_card_outlined,
                    title: 'EcoCash SIM',
                    detail: sim?.label ?? 'Not chosen',
                    onTap: _chooseSim,
                  ),
              ]),
              _Group('Appearance', [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: SegmentedChoice<ThemeMode>(
                    options: const {
                      ThemeMode.system: 'System',
                      ThemeMode.light: 'Light',
                      ThemeMode.dark: 'Dark',
                    },
                    isSelected: (mode) => mode == settings.themeMode,
                    onChanged: settings.setThemeMode,
                  ),
                ),
              ]),
            ],
            second: [
              _Group('Privacy', [
                _Row(
                  icon: Icons.visibility_off_outlined,
                  title: 'Hide balance',
                  isOn: settings.hideBalance,
                  onSwitch: (on) async {
                    if (!on && !await services.lock.unlock()) return;
                    await settings.setHideBalance(on);
                    services.lock.followSetting();
                  },
                ),
                _Row(
                  icon: Icons.fingerprint_rounded,
                  title: 'App lock',
                  detail: 'Fingerprint, face or phone PIN',
                  isOn: settings.appLock,
                  onSwitch: _setAppLock,
                ),
                _Row(
                  icon: Icons.storefront_outlined,
                  title: 'Shop and cashier',
                  detail: shop.isEmpty ? 'Shown on reports' : shop,
                  onTap: _editShop,
                ),
                _Row(
                  icon: Icons.schedule_rounded,
                  title: 'Keep records for',
                  detail: '${settings.keepMonths} months',
                  onTap: _chooseKeep,
                ),
                _Row(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy policy',
                  detail: services.automatic == null
                      ? null
                      : 'For the Play Store app',
                  onTap: () => _try(
                    () => services.phone.openUrl(
                      'https://joemunapo.github.io/shortcode_app/privacy-policy/',
                    ),
                    'Couldn’t open the link.',
                  ),
                ),
                _Row(
                  icon: Icons.delete_outline_rounded,
                  title: 'Delete activity',
                  detail: 'From this phone only',
                  onTap: _deleteActivity,
                ),
              ]),
              _Group('About', [
                _Row(
                  icon: Icons.ios_share_rounded,
                  title: 'Share Shortcode',
                  onTap: () => _try(
                    () => services.phone.shareText(AboutFooter.shareText),
                    'Couldn’t open sharing.',
                  ),
                ),
              ]),
              AboutFooter(
                phoneService: services.phone,
                onError: (message) => showMessage(context, message),
              ),
              const FinePrint(
                'Not an official EcoCash app.',
                align: TextAlign.center,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.rows);

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title),
        const SizedBox(height: 4),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const Divider(),
                row,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.detail,
    this.onTap,
    this.isOn,
    this.onSwitch,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onTap;
  final bool? isOn;
  final ValueChanged<bool>? onSwitch;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 22, color: p.accent),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (detail != null)
                  Text(detail!, style: TextStyle(color: p.muted, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (isOn != null)
            Switch(value: isOn!, onChanged: onSwitch)
          else if (onTap != null)
            Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
    );
    return MergeSemantics(
      child: InkWell(
        onTap: isOn == null ? onTap : () => onSwitch!(!isOn!),
        child: content,
      ),
    );
  }
}

class _LimitForm extends StatefulWidget {
  const _LimitForm({required this.current});

  final int current;

  @override
  State<_LimitForm> createState() => _LimitFormState();
}

class _LimitFormState extends State<_LimitForm> {
  late final _amount = TextEditingController(text: '${widget.current}');
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final usd = int.tryParse(_amount.text.trim());
    if (usd == null || !AppSettings.isValidCashInMax(usd)) {
      setState(() => _error = 'Enter 1 to ${AppSettings.highestCashInMax}.');
      return;
    }
    Navigator.pop(context, usd);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        FormFieldBox(
          controller: _amount,
          label: 'Highest amount',
          hint: '500',
          isMoney: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          error: _error,
          onChanged: (_) => setState(() => _error = null),
        ),
        ElevatedButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

class _ShopForm extends StatefulWidget {
  const _ShopForm({required this.settings});

  final AppSettings settings;

  @override
  State<_ShopForm> createState() => _ShopFormState();
}

class _ShopFormState extends State<_ShopForm> {
  late final _shop = TextEditingController(text: widget.settings.shop);
  late final _cashier = TextEditingController(text: widget.settings.cashier);

  @override
  void dispose() {
    _shop.dispose();
    _cashier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        FormFieldBox(
          controller: _shop,
          label: 'Shop',
          hint: 'Main Shop',
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
        ),
        FormFieldBox(
          controller: _cashier,
          label: 'Cashier',
          hint: 'T.M.',
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
        ),
        ElevatedButton(
          onPressed: () async {
            final navigator = Navigator.of(context);
            await widget.settings.setShopAndCashier(_shop.text, _cashier.text);
            if (navigator.mounted) navigator.pop();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
