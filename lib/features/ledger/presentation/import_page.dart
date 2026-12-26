import 'package:flutter/material.dart' hide Flow;
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../../shortcode/data/saved_targets_repository.dart';
import '../../shortcode/domain/saved_target.dart';
import '../domain/ecocash_sms_parser.dart';
import '../domain/ledger_entry.dart';
import '../domain/sms_match.dart';
import 'entry_widgets.dart';
import 'transaction_page.dart';

/// [text] only fills the box. Nothing is saved until the person taps Save.
Future<void> openImport(
  BuildContext context, {
  String text = '',
  bool isShared = false,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => LockGate(
      child: ImportPage(text: text, isShared: isShared),
    ),
  ),
);

class ImportPage extends StatefulWidget {
  const ImportPage({this.text = '', this.isShared = false, super.key});

  final String text;
  final bool isShared;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  late final _text = TextEditingController(text: widget.text);
  Map<String, String> _names = const {};
  bool _hasSecret = false;
  bool _isSaving = false;

  /// Set when the person corrects the time. EcoCash messages carry none.
  DateTime? _enteredTime;

  /// The chosen record. Only used when a match needs review.
  String? _matchId;
  bool _choseNone = false;

  @override
  void initState() {
    super.initState();
    _dropSecret();
    _text.addListener(_onChanged);
    _loadNames();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadNames() async {
    final saved = SavedTargetsRepository();
    final targets = [
      ...await saved.load(TargetType.phone),
      ...await saved.load(TargetType.agentCode),
    ];
    if (!mounted) return;
    setState(() {
      _names = {
        for (final t in targets)
          if (t.isNamed) t.value: t.name,
      };
    });
  }

  void _onChanged() => setState(() {
    _matchId = null;
    _choseNone = false;
    if (_text.text.isNotEmpty) _hasSecret = false;
  });

  /// A PIN or one-time code does not stay on screen.
  void _dropSecret() {
    if (const EcoCashSmsParser().parse(_text.text).verdict !=
        SmsVerdict.secret) {
      return;
    }
    _text.clear();
    _hasSecret = true;
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted || text == null) return;
    setState(() {
      _text.text = text;
      _dropSecret();
    });
  }

  Future<void> _changeTime(DateTime now) async {
    final wall = toHarareWallClock(_enteredTime ?? now);
    final today = toHarareWallClock(now);
    final day = await showDatePicker(
      context: context,
      initialDate: wall,
      firstDate: DateTime(today.year - 1, today.month, today.day),
      lastDate: today,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(wall),
    );
    if (time == null || !mounted) return;
    final chosen = fromHarare(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _enteredTime = chosen.isAfter(now) ? now : chosen;
      _matchId = null;
      _choseNone = false;
    });
  }

  Future<void> _save(ImportPreview preview, DateTime at) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final services = AppScope.read(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final entry = await services.ledger.importSms(
      preview,
      source: widget.isShared ? EntrySource.smsShared : EntrySource.smsPasted,
      at: at,
      timeSource: _enteredTime == null
          ? TimeSource.imported
          : TimeSource.entered,
      matchId: switch (preview.outcome) {
        ImportOutcome.matched => preview.candidates.single.id,
        ImportOutcome.ambiguous => _matchId,
        _ => null,
      },
    );
    if (entry == null || !mounted) return;
    navigator.pushReplacement(
      MaterialPageRoute<void>(builder: (_) => TransactionPage(id: entry.id)),
    );

    final low = services.settings.lowFloatUsd;
    final balance = entry.walletBalanceMinor;
    if (low != null &&
        balance != null &&
        entry.currency == Currency.usd &&
        services.ledger.lastBalance?.id == entry.id &&
        balance < low * 100) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            services.lock.isBalanceHidden
                ? 'Your float is low.'
                : 'Low float: ${formatMoney(balance)}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final now = services.ledger.now();
    final at = _enteredTime ?? now;
    final hasText = _text.text.trim().isNotEmpty;
    final preview = hasText && services.ledger.isLoaded
        ? services.ledger.previewSms(
            _text.text,
            at: at,
            nameFor: (number) => _names[number],
          )
        : null;

    return PageScaffold(
      title: 'Import SMS',
      children: [
        Text(
          'Paste one message, or share it from your SMS app.',
          style: TextStyle(color: context.palette.muted, fontSize: 14),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              'EcoCash message',
              trailing: TextButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste_rounded, size: 19),
                label: const Text('Paste'),
              ),
            ),
            Semantics(
              label: 'EcoCash message',
              child: TextField(
                controller: _text,
                minLines: 4,
                maxLines: 8,
                autocorrect: false,
                enableSuggestions: false,
                style: TextStyle(color: context.palette.ink, fontSize: 15),
              ),
            ),
          ],
        ),
        if (_hasSecret)
          const Notice(
            'PIN and code messages can’t be imported.',
            tone: Tone.danger,
          ),
        if (preview != null) ..._result(preview, at, now),
        const FinePrint(
          'The message text isn’t kept.',
          icon: Icons.lock_outline_rounded,
        ),
      ],
    );
  }

  List<Widget> _result(ImportPreview preview, DateTime at, DateTime now) {
    final sms = preview.sms;
    final currency = sms.currency ?? Currency.usd;
    String money(int? minor) =>
        minor == null ? 'Missing' : formatMoney(minor, currency);
    final facts = <(String, String)>[
      ('Type', sms.kind.label),
      if (sms.amountMinor != null) ('Amount', money(sms.amountMinor)),
      if (sms.name != null)
        (sms.kind.usualWallet == Flow.into ? 'From' : 'Recipient', sms.name!),
      ('Reference', sms.reference ?? 'Missing'),
      if (sms.commissionMinor != null)
        ('Commission', money(sms.commissionMinor)),
      if (sms.commissionBalanceMinor != null)
        ('Commission balance', money(sms.commissionBalanceMinor)),
      if (sms.kind != EntryKind.commissionBalance)
        ('Balance after', money(sms.walletBalanceMinor)),
    ];
    final note = currency == Currency.zwg && sms.isRecognised
        ? const Notice(
            'Kept apart from your USD totals.',
            tone: Tone.neutral,
            icon: Icons.info_outline_rounded,
          )
        : null;
    final save = ElevatedButton.icon(
      onPressed: _isSaving ? null : () => _save(preview, at),
      icon: const Icon(Icons.check_rounded, size: 21),
      label: const Text('Save'),
    );
    final review = [
      const Notice(
        'Copy the whole message and paste again. '
        'Saved for review, it stays out of totals.',
        tone: Tone.danger,
      ),
      OutlinedButton(
        onPressed: _isSaving ? null : () => _save(preview, at),
        child: const Text('Save for review'),
      ),
    ];

    switch (preview.outcome) {
      case ImportOutcome.rejected:
        return [
          Notice(
            sms.verdict == SmsVerdict.secret
                ? 'PIN and code messages can’t be imported.'
                : 'Message not recognised. Check the EcoCash confirmation.',
            tone: Tone.danger,
          ),
        ];
      case ImportOutcome.duplicate:
        final saved = preview.existing!;
        return [
          _facts(
            'Already saved',
            const StatusPill(
              'No change',
              icon: Icons.check_rounded,
              tone: Tone.good,
            ),
            [
              ('Reference', saved.reference ?? 'Missing'),
              ('Amount', money(saved.amountMinor)),
              ('Saved', formatWhen(saved.smsAt ?? saved.createdAt, now)),
            ],
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => TransactionPage(id: saved.id),
              ),
            ),
            child: const Text('View transaction'),
          ),
        ];
      case ImportOutcome.incomplete:
        return [
          _facts(
            'Details missing',
            const StatusPill(
              'Incomplete',
              icon: Icons.warning_amber_rounded,
              tone: Tone.danger,
            ),
            facts,
          ),
          ...review,
        ];
      case ImportOutcome.conflict:
        return [
          _facts(
            'Check the details',
            const StatusPill(
              'Needs review',
              icon: Icons.warning_amber_rounded,
              tone: Tone.danger,
            ),
            facts,
          ),
          Notice(ReviewReason.conflict.label, tone: Tone.danger),
          OutlinedButton(
            onPressed: _isSaving ? null : () => _save(preview, at),
            child: const Text('Save for review'),
          ),
        ];
      case ImportOutcome.matched:
        final record = preview.candidates.single;
        return [
          _facts('Check the details', _recognised(currency), facts),
          Notice(
            'Matches your ${formatWhen(record.occurredAt, now)} '
            '${record.source == EntrySource.dial ? 'dial' : 'record'}.',
            tone: Tone.neutral,
            icon: Icons.check_rounded,
          ),
          ?note,
          save,
        ];
      case ImportOutcome.ambiguous:
        return [
          _facts('Check the details', _recognised(currency), facts),
          SectionTitle(
            sms.kind == EntryKind.cashOut
                ? 'Already recorded this Cash Out?'
                : 'Which dial was it?',
          ),
          for (final record in preview.candidates)
            ChoiceTile(
              title:
                  '${record.source == EntrySource.dial ? 'Dialled' : 'Recorded'} '
                  '${formatWhen(record.occurredAt, now)}',
              detail: record.displayNumber,
              trailing: formatFigure(record.amountMinor!, currency),
              isSelected: _matchId == record.id,
              onTap: () => setState(() {
                _matchId = record.id;
                _choseNone = false;
              }),
            ),
          ChoiceTile(
            title: sms.kind == EntryKind.cashOut
                ? 'New Cash Out'
                : 'None of these',
            isSelected: _choseNone,
            onTap: () => setState(() {
              _matchId = null;
              _choseNone = true;
            }),
          ),
          if (_choseNone) _timeRow(at, now),
          ElevatedButton.icon(
            onPressed: _isSaving || (_matchId == null && !_choseNone)
                ? null
                : () => _save(preview, at),
            icon: const Icon(Icons.check_rounded, size: 21),
            label: const Text('Save'),
          ),
        ];
      case ImportOutcome.unmatched:
        return [
          _facts('Check the details', _recognised(currency), facts),
          _timeRow(at, now),
          ?note,
          save,
        ];
    }
  }

  Widget _recognised(Currency currency) => currency == Currency.usd
      ? const StatusPill(
          'Recognised',
          icon: Icons.check_rounded,
          tone: Tone.good,
        )
      : StatusPill(
          currency.code,
          icon: Icons.payments_outlined,
          tone: Tone.neutral,
        );

  Widget _facts(String title, Widget pill, List<(String, String)> facts) =>
      Panel(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(
          children: [
            SectionTitle(title, trailing: pill),
            for (final (i, (label, value)) in facts.indexed)
              FigureRow(label, value, isLast: i == facts.length - 1),
          ],
        ),
      );

  Widget _timeRow(DateTime at, DateTime now) => Panel(
    padding: const EdgeInsets.only(left: 16, right: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            _enteredTime == null
                ? 'Time · now'
                : 'Time · ${formatWhen(at, now)}',
            style: TextStyle(color: context.palette.muted, fontSize: 15),
          ),
        ),
        TextButton(
          onPressed: () => _changeTime(now),
          child: const Text('Change'),
        ),
      ],
    ),
  );
}
