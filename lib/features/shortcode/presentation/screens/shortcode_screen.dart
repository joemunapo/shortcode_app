import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/app_scope.dart';
import '../../../../core/harare_time.dart';
import '../../../../core/platform/native_phone_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../ledger/domain/ledger_entry.dart';
import '../../../ledger/presentation/balance_history_page.dart';
import '../../../ledger/presentation/balance_strip.dart';
import '../../../ledger/presentation/import_page.dart';
import '../../data/saved_targets_repository.dart';
import '../../domain/saved_target.dart';
import '../../domain/shortcode_builder.dart';
import '../../domain/shortcode_method.dart';
import '../../domain/smart_paste_parser.dart';
import '../../domain/smart_paste_plan.dart';
import '../widgets/action_selector.dart';
import '../widgets/brand_bar.dart';
import '../widgets/dial_dock.dart';
import '../widgets/dial_sheets.dart';
import '../widgets/labeled_input.dart';
import '../widgets/save_target_sheet.dart';
import '../widgets/saved_target_chips.dart';
import '../widgets/smart_paste_sheet.dart';

class ShortcodeScreen extends StatefulWidget {
  const ShortcodeScreen({super.key});

  @override
  State<ShortcodeScreen> createState() => ShortcodeScreenState();
}

class ShortcodeScreenState extends State<ShortcodeScreen>
    with WidgetsBindingObserver {
  static const _lastSenderKey = 'cash_deposit_last_sender';

  // Reject the whole edit. Stripping punctuation could turn 2.50 into 250.
  static final _digits = TextInputFormatter.withFunction(
    (old, next) =>
        RegExp(r'^\d*$').hasMatch(next.text) ? next : TextEditingValue.empty,
  );

  final _senderController = TextEditingController();
  final _targetController = TextEditingController();
  final _amountController = TextEditingController();
  final _builder = const ShortcodeBuilder();
  final _pasteParser = const SmartPasteParser();
  final _savedRepo = SavedTargetsRepository();

  ShortcodeMethod _method = ShortcodeMethod.agentToAgent;
  List<SavedTarget> _targets = const [];
  DialStatus _dialStatus = const DialStatus();
  bool _isDialling = false;
  final _amountKey = GlobalKey();

  /// Fields filled by Smart Paste and not edited since.
  final Map<TextEditingController, String> _pasted = {};

  TargetType get _targetType => _typeOf(_method);

  static TargetType _typeOf(ShortcodeMethod method) =>
      method.needsAgentCode ? TargetType.agentCode : TargetType.phone;

  List<TextEditingController> get _controllers => [
    _senderController,
    _targetController,
    _amountController,
  ];

  AppServices get _services => AppScope.read(context);
  NativePhoneService get _phone => _services.phone;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final controller in _controllers) {
      controller.addListener(_onEdited);
    }
    _loadTargets();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPhone());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A SIM or the phone permission may have changed meanwhile.
    if (state == AppLifecycleState.resumed) _checkPhone();
  }

  Future<void> _checkPhone() async {
    if (!mounted) return;
    try {
      final status = await _phone.dialStatus();
      if (mounted) setState(() => _dialStatus = status);
    } on PlatformException {
      // Dialling reports its own failure.
    }
  }

  void _onEdited() => setState(() {
    _pasted.removeWhere((controller, value) => controller.text != value);
  });

  ShortcodeBuildResult _build(int cashInMaxUsd) => _builder.build(
    method: _method,
    rawTarget: _targetController.text,
    rawAmount: _amountController.text,
    rawSender: _senderController.text,
    cashInMaxUsd: cashInMaxUsd,
  );

  String? get _validTarget => _builder.normalizedValidTarget(
    method: _method,
    rawTarget: _targetController.text,
  );

  Future<void> _selectMethod(ShortcodeMethod method) async {
    setState(() => _method = method);
    for (final controller in _controllers) {
      controller.clear();
    }
    await Future.wait([
      _loadTargets(),
      if (method.needsSenderNumber) _prefillLastSender(),
    ]);
  }

  /// Opens a transaction type with the recipient filled in. The amount is
  /// always typed again.
  Future<void> prepare(ShortcodeMethod method, String target) async {
    await _selectMethod(method);
    if (mounted && _method == method) _targetController.text = target;
  }

  Future<void> _prefillLastSender() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString(_lastSenderKey);
    if (!mounted || last == null || last.isEmpty) return;
    if (!_method.needsSenderNumber || _senderController.text.isNotEmpty) return;
    _senderController.text = last;
  }

  Future<void> _rememberSender(String sender) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSenderKey, sender);
  }

  Future<void> _loadTargets() async {
    final type = _targetType;
    final targets = await _savedRepo.load(type);
    if (!mounted || type != _targetType) return;
    setState(() => _targets = targets);
  }

  SavedTarget? _entryFor(String value) =>
      _targets.where((t) => t.value == value).firstOrNull;

  // Smart Paste

  /// Reads the clipboard once, because the person tapped Paste. The text is
  /// never stored, and this never dials.
  Future<void> _paste(PasteRole into) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      showMessage(context, 'Nothing to paste.');
      return;
    }
    await _services.settings.load();
    if (!mounted) return;

    var plan = _planFor(text, into);
    if (plan.switchTo.isNotEmpty) {
      final method = await showPasteMethodSheet(
        context,
        options: plan.switchTo,
      );
      if (method == null || !mounted) return;
      await _selectMethod(method);
      if (!mounted) return;
      plan = _planFor(text, into);
    }

    if (plan.foundNothing || plan.switchTo.isNotEmpty) {
      showMessage(
        context,
        plan.notes.isEmpty
            ? 'No number or amount found.'
            : plan.notes.join(' '),
      );
      return;
    }
    if (!plan.needsReview) {
      _fill(
        sender: plan.sender.settled,
        target: plan.target.settled,
        amount: plan.amount.settled,
      );
      if (plan.notes.isNotEmpty) showMessage(context, plan.notes.join(' '));
      return;
    }

    final choice = await showSmartPasteSheet(context, plan);
    if (choice == null || !mounted) return;
    if (choice.wantsImport) {
      await openImport(context, text: text);
      return;
    }
    _fill(sender: choice.sender, target: choice.target, amount: choice.amount);
  }

  SmartPastePlan _planFor(String text, PasteRole into) => SmartPastePlan.from(
    _pasteParser.read(text, _method),
    method: _method,
    pasteInto: into,
    currentSender: _senderController.text,
    currentTarget: _targetController.text,
    currentAmount: _amountController.text,
    cashInMaxUsd: _services.settings.cashInMaxUsd,
  );

  void _fill({String? sender, String? target, int? amount}) {
    void put(TextEditingController controller, String? value) {
      if (value == null) return;
      _pasted[controller] = value;
      controller.text = value;
    }

    put(_senderController, sender);
    put(_targetController, target);
    put(_amountController, amount?.toString());
    setState(() {});
  }

  /// The amount comes next, so it must not need a scroll. Nothing moves when
  /// it is already in view.
  void _useSaved(SavedTarget entry) {
    _targetController.text = entry.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final amount = _amountKey.currentContext;
      if (amount == null || !amount.mounted) return;
      Scrollable.ensureVisible(
        amount,
        duration: MediaQuery.disableAnimationsOf(amount)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _pickContactInto(TextEditingController controller) async {
    try {
      final phone = await _phone.pickContactPhone();
      if (phone == null || phone.trim().isEmpty) return;
      controller.text = _builder.normalizePhoneCandidate(phone);
    } on PlatformException catch (error) {
      if (mounted) {
        showMessage(context, error.message ?? 'Couldn’t open contacts.');
      }
    }
  }

  // Dialling

  Future<void> _dial() async {
    if (_isDialling) return;
    setState(() => _isDialling = true);
    try {
      // The saved limit must be known before the amount is accepted.
      await _services.settings.load();
      if (!mounted) return;
      final result = _build(_services.settings.cashInMaxUsd);
      if (!result.isValid) {
        showMessage(context, result.error!);
        return;
      }
      await _placeCall(result.code);
    } finally {
      if (mounted) setState(() => _isDialling = false);
    }
  }

  Future<void> _placeCall(String code) async {
    final services = _services;
    final method = _method;
    final target = _validTarget!;
    final sender = method.needsSenderNumber
        ? _builder.normalizedValidPhone(_senderController.text)
        : null;

    // Saved beside the call so the dial never waits for storage.
    final attempt = services.ledger.recordAttempt(
      kind: EntryKind.ofMethod(method),
      amountMinor: _builder.validAmount(_amountController.text)! * 100,
      number: target,
      sender: sender,
    );
    try {
      await services.phone.placeCall(code, simId: services.settings.simId);
    } on DialException catch (error) {
      await services.ledger.remove((await attempt).id);
      if (mounted) await _onNotDialled(error, code);
      return;
    }

    if (sender != null) await _rememberSender(sender);
    if (mounted && _method == method) {
      _targetController.clear();
      _amountController.clear();
    }
    await _recordUse(_typeOf(method), target);
    await _checkPhone();
  }

  /// Nothing was dialled. Each way forward needs another tap.
  Future<void> _onNotDialled(DialException error, String code) async {
    switch (error.failure) {
      case DialFailure.chooseSim:
        await _chooseSim(error.sims);
      case DialFailure.noPhoneLine:
        await _checkPhone();
        if (mounted) showMessage(context, 'This device can’t dial.');
      case DialFailure.permissionDenied:
      case DialFailure.failed:
        final next = await showNotDialledSheet(context, failure: error.failure);
        try {
          switch (next) {
            case DialFallback.settings:
              await _phone.openAppSettings();
            case DialFallback.openDialer:
              await _phone.openDialer(code);
            case null:
          }
        } on Exception {
          if (mounted) showMessage(context, 'Couldn’t open the phone app.');
        }
    }
  }

  Future<void> _chooseSim(List<DialSim> sims) async {
    final settings = _services.settings;
    final sim = await showSimSheet(
      context,
      sims: sims,
      currentId: settings.simId,
    );
    if (sim != null) await settings.setSim(sim.id, sim.label);
  }

  Future<void> _recordUse(TargetType type, String value) async {
    final targets = await _savedRepo.recordUse(type, value);
    if (!mounted) return;
    if (type == _targetType) setState(() => _targets = targets);

    if (targets.any((t) => t.value == value && t.isNamed)) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${formatTargetValue(type, value)} added to recents'),
          action: SnackBarAction(
            label: 'Name it',
            onPressed: () => _openSaveSheet(type, value),
          ),
        ),
      );
  }

  Future<void> _openSaveSheet(
    TargetType type,
    String value, {
    SavedTarget? existing,
  }) async {
    existing ??= _entryFor(value);
    final result = await showSaveTargetSheet(
      context,
      displayValue: formatTargetValue(type, value),
      typeLabel: type == TargetType.agentCode ? 'Agent code' : 'Phone number',
      initialName: existing?.name,
      initialNickname: existing?.nickname,
      canRemove: existing != null,
    );
    if (result == null || !mounted) return;

    final targets = result.removed
        ? await _savedRepo.remove(type, value)
        : await _savedRepo.saveNamed(
            type,
            value,
            name: result.name,
            nickname: result.nickname,
          );
    if (!mounted) return;
    if (type == _targetType) setState(() => _targets = targets);
    showMessage(context, result.removed ? 'Removed.' : 'Saved.');
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final result = _build(services.settings.cashInMaxUsd);

    // The top edge stays clear, so nothing scrolls under the clock.
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= AppLayout.twoPaneWidth;
          final dock = _dock(
            services,
            result,
            isPanel: isWide,
            isCompact: constraints.maxHeight < 460,
          );
          if (!isWide) {
            return Column(
              children: [
                Expanded(
                  child: _scroll(
                    maxWidth: AppLayout.maxContentWidth,
                    top: 4,
                    children: _form(services, result),
                  ),
                ),
                dock,
              ],
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.maxWideWidth,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 11,
                    child: _scroll(top: 16, children: _form(services, result)),
                  ),
                  Expanded(
                    flex: 10,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(8, 24, 16, 16),
                      child: dock,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _scroll({
    required double top,
    required List<Widget> children,
    double maxWidth = double.infinity,
  }) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, top, 16, 16),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dock(
    AppServices services,
    ShortcodeBuildResult result, {
    required bool isPanel,
    required bool isCompact,
  }) {
    final target = _validTarget;
    final amount = _builder.validAmount(_amountController.text);
    final earlier =
        !_isDialling && result.isValid && target != null && amount != null
        ? services.ledger.recentAttempt(
            EntryKind.ofMethod(_method),
            target,
            amount * 100,
          )
        : null;
    final sims = _dialStatus.sims;
    final chosen = sims
        .where((s) => s.id == services.settings.simId)
        .firstOrNull;
    return DialDock(
      preview: CodePreview(
        result.code,
        target: target == null
            ? ''
            : _method.stripLeadingZero
            ? target.substring(1)
            : target,
        amount: amount?.toString() ?? '',
      ),
      isValid: result.isValid,
      isBusy: _isDialling,
      onDial: _dial,
      hasPhoneLine: _dialStatus.hasPhoneLine,
      simLabel: sims.length == 1
          ? sims.single.label
          : chosen?.label ?? (sims.length > 1 ? 'No SIM chosen' : null),
      onChangeSim: sims.length > 1 ? () => _chooseSim(sims) : null,
      warning: earlier == null
          ? null
          : 'Dialled at ${formatClock(earlier.occurredAt)}. '
                'Check for the SMS first.',
      isCompact: isCompact,
      isPanel: isPanel,
    );
  }

  List<Widget> _phoneActions(TextEditingController controller, PasteRole role) {
    return [
      FieldAction(
        icon: Icons.content_paste_rounded,
        label: 'Paste',
        onTap: () => _paste(role),
      ),
      FieldAction(
        icon: Icons.contacts_rounded,
        label: 'Contacts',
        onTap: () => _pickContactInto(controller),
      ),
    ];
  }

  List<Widget> _form(AppServices services, ShortcodeBuildResult result) {
    final isAgentCode = _method.needsAgentCode;
    final target = _validTarget;
    final matched = target == null ? null : _entryFor(target);
    final named = (matched?.isNamed ?? false) ? matched : null;
    final amount = _builder.validAmount(_amountController.text);
    final max = services.settings.cashInMaxUsd;
    final p = context.palette;

    return [
      BrandBar(onImport: () => openImport(context)),
      const SizedBox(height: 4),
      BalanceStrip(
        onImport: () => openImport(context),
        onOpenHistory: () => openBalanceHistory(context),
      ),
      const SizedBox(height: 10),
      ActionSelector(selected: _method, onChanged: _selectMethod),
      const SizedBox(height: 4),
      if (_method.needsSenderNumber) ...[
        LabeledInput(
          controller: _senderController,
          label: _method.senderLabel,
          hint: _method.senderHint,
          keyboardType: TextInputType.phone,
          isPasted: _pasted.containsKey(_senderController),
          actions: _phoneActions(_senderController, PasteRole.sender),
        ),
        const SizedBox(height: 4),
      ],
      LabeledInput(
        controller: _targetController,
        label: _method.numberLabel,
        hint: _method.numberHint,
        keyboardType: TextInputType.phone,
        inputFormatters: isAgentCode ? [_digits] : const [],
        isPasted: _pasted.containsKey(_targetController),
        actions: [
          if (isAgentCode)
            FieldAction(
              icon: Icons.content_paste_rounded,
              label: 'Paste',
              onTap: () => _paste(PasteRole.recipient),
            )
          else
            ..._phoneActions(_targetController, PasteRole.recipient),
          if (target != null)
            FieldAction(
              icon: named != null
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_add_outlined,
              label: named != null ? 'Edit saved name' : 'Save',
              onTap: () =>
                  _openSaveSheet(_targetType, target, existing: matched),
            ),
        ],
      ),
      if (named != null) ...[
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.check_circle_rounded, size: 16, color: p.accent),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                named.nickname == null
                    ? named.name
                    : '${named.name} · “${named.nickname}”',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
      if (_targets.isNotEmpty) ...[
        const SizedBox(height: 8),
        SavedTargetChips(
          type: _targetType,
          entries: _targets,
          selectedValue: target,
          onSelected: _useSaved,
          onLongPress: (entry) =>
              _openSaveSheet(_targetType, entry.value, existing: entry),
        ),
      ],
      const SizedBox(height: 8),
      LabeledInput(
        key: _amountKey,
        controller: _amountController,
        label: _method.amountLabel,
        hint: 'e.g. 10',
        keyboardType: TextInputType.number,
        inputFormatters: [_digits],
        isPasted: _pasted.containsKey(_amountController),
        error: amount != null && _builder.exceedsCashInMax(_method, amount, max)
            ? 'Enter USD $max or less.'
            : null,
      ),
    ];
  }
}
