import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../domain/saved_target.dart';
import '../../domain/shortcode_method.dart';
import '../../domain/smart_paste_plan.dart';

/// What the person agreed to fill. Null fields stay as they are.
class PasteChoice {
  const PasteChoice({this.sender, this.target, this.amount})
    : wantsImport = false;
  const PasteChoice.importInstead()
    : sender = null,
      target = null,
      amount = null,
      wantsImport = true;

  final String? sender;
  final String? target;
  final int? amount;
  final bool wantsImport;
}

/// Asks which transaction type the pasted text is for.
Future<ShortcodeMethod?> showPasteMethodSheet(
  BuildContext context, {
  required ShortcodeMethod current,
  required List<ShortcodeMethod> options,
}) {
  final only = options.length == 1 ? options.single : null;
  return showAppSheet<ShortcodeMethod>(
    context,
    title: only != null ? 'Switch to ${only.title}?' : 'What is this for?',
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final method in options)
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, method),
            icon: Icon(method.icon, size: 20),
            label: Text(method.title),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Keep ${current.title}'),
        ),
      ],
    ),
  );
}

Future<PasteChoice?> showSmartPasteSheet(
  BuildContext context,
  SmartPastePlan plan,
) {
  return showAppSheet<PasteChoice>(
    context,
    title: plan.looksLikeConfirmation ? 'Already paid?' : 'Check the paste',
    subtitle: plan.looksLikeConfirmation
        ? 'This is an EcoCash confirmation. Dialling again pays twice.'
        : null,
    builder: (context) => _SmartPasteForm(plan),
  );
}

class _SmartPasteForm extends StatefulWidget {
  const _SmartPasteForm(this.plan);

  final SmartPastePlan plan;

  @override
  State<_SmartPasteForm> createState() => _SmartPasteFormState();
}

/// A decision for one field: a value, or null to leave the field alone.
class _Decision<T> {
  const _Decision(this.value);

  final T? value;
}

class _SmartPasteFormState extends State<_SmartPasteForm> {
  _Decision<String>? _sender;
  _Decision<String>? _target;
  _Decision<int>? _amount;

  SmartPastePlan get plan => widget.plan;
  ShortcodeMethod get method => plan.method;
  bool get _hasRoles => plan.unassigned.isNotEmpty;

  @override
  void initState() {
    super.initState();
    // Fields without any doubt are settled already and only shown.
    if (!plan.sender.needsChoice) _sender = _Decision(plan.sender.settled);
    if (!plan.target.needsChoice) _target = _Decision(plan.target.settled);
    if (!plan.amount.needsChoice) _amount = _Decision(plan.amount.settled);
    if (_hasRoles) _sender = _target = null;
  }

  String _format(String value) => formatTargetValue(
    method.needsAgentCode ? TargetType.agentCode : TargetType.phone,
    value,
  );

  void _chooseSender(String value) => setState(() {
    _sender = _Decision(value);
    final others = plan.unassigned.where((n) => n != value).toList();
    // With two numbers, choosing one role settles the other.
    if (others.length == 1) {
      _target = _Decision(others.single);
    } else if (_target?.value == value) {
      _target = null;
    }
  });

  void _chooseTarget(String value) => setState(() {
    _target = _Decision(value);
    final others = plan.unassigned.where((n) => n != value).toList();
    if (others.length == 1) {
      _sender = _Decision(others.single);
    } else if (_sender?.value == value) {
      _sender = null;
    }
  });

  @override
  Widget build(BuildContext context) {
    final isComplete = _sender != null && _target != null && _amount != null;
    final fillsSomething =
        _sender?.value != null ||
        _target?.value != null ||
        _amount?.value != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (plan.looksLikeConfirmation)
          ElevatedButton.icon(
            onPressed: () =>
                Navigator.pop(context, const PasteChoice.importInstead()),
            icon: const Icon(Icons.move_to_inbox_rounded, size: 21),
            label: const Text('Import SMS'),
          ),
        for (final note in plan.notes) Notice(note),
        if (_hasRoles) ...[
          _section(method.senderLabel, [
            for (final number in plan.unassigned)
              ChoiceTile(
                title: _format(number),
                isSelected: _sender?.value == number,
                onTap: () => _chooseSender(number),
              ),
          ]),
          _section(method.numberLabel, [
            for (final number in plan.unassigned)
              ChoiceTile(
                title: _format(number),
                isSelected: _target?.value == number,
                onTap: () => _chooseTarget(number),
              ),
          ]),
        ] else ...[
          if (!plan.sender.isEmpty)
            _field(
              method.senderLabel,
              plan.sender,
              _sender,
              _format,
              (d) => _sender = d,
            ),
          if (!plan.target.isEmpty)
            _field(
              method.numberLabel,
              plan.target,
              _target,
              _format,
              (d) => _target = d,
            ),
        ],
        if (!plan.amount.isEmpty)
          _field(
            method.amountLabel,
            plan.amount,
            _amount,
            (a) => 'USD $a',
            (d) => _amount = d,
          ),
        if (plan.looksLikeConfirmation)
          OutlinedButton(
            onPressed: isComplete && fillsSomething ? _fill : null,
            child: const Text('Fill in anyway'),
          )
        else
          ElevatedButton(
            onPressed: isComplete ? _fill : null,
            child: const Text('Fill in'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  void _fill() => Navigator.pop(
    context,
    PasteChoice(
      sender: _sender?.value,
      target: _target?.value,
      amount: _amount?.value,
    ),
  );

  Widget _field<T>(
    String label,
    PasteField<T> field,
    _Decision<T>? decision,
    String Function(T value) format,
    void Function(_Decision<T> decision) onChosen,
  ) {
    if (!field.needsChoice) {
      return FigureRow(label, format(field.settled as T), isLast: true);
    }
    final current = field.current;
    return _section(label, [
      for (final option in field.options)
        ChoiceTile(
          title: format(option),
          detail: field.blocked.contains(option) ? 'Above your limit' : null,
          isSelected: decision?.value == option,
          onTap: field.blocked.contains(option)
              ? null
              : () => setState(() => onChosen(_Decision(option))),
        ),
      ChoiceTile(
        title: current == null ? 'Leave empty' : 'Keep ${format(current)}',
        isSelected: decision != null && decision.value == null,
        onTap: () => setState(() => onChosen(_Decision<T>(null))),
      ),
    ]);
  }

  Widget _section(String label, List<Widget> options) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Semantics(
        header: true,
        child: Text(
          label,
          style: TextStyle(
            color: context.palette.ink,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      ...options,
    ],
  );
}
