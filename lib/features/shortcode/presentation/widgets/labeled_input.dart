import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';

class LabeledInput extends StatelessWidget {
  const LabeledInput({
    required this.controller,
    required this.label,
    required this.hint,
    required this.keyboardType,
    this.inputFormatters = const [],
    this.actions = const [],
    this.isPasted = false,
    this.error,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType keyboardType;
  final List<TextInputFormatter> inputFormatters;

  /// Buttons at the end of the label row.
  final List<Widget> actions;

  /// The value came from Smart Paste and has not been edited since.
  final bool isPasted;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pastedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: p.accent, width: 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: actions.isEmpty ? 28 : 48),
          child: Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: p.ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              ...actions,
            ],
          ),
        ),
        Semantics(
          label: isPasted ? '$label, from paste, check it' : label,
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            textInputAction: TextInputAction.next,
            style: TextStyle(
              color: isPasted ? p.amountInk : p.ink,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              hintText: hint,
              errorText: error,
              errorMaxLines: 3,
              fillColor: isPasted ? p.amount : null,
              enabledBorder: isPasted ? pastedBorder : null,
              suffixIcon: isPasted
                  ? Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Icon(
                            Icons.content_paste_rounded,
                            size: 15,
                            color: p.amountInk,
                          ),
                          Text(
                            'Pasted',
                            style: TextStyle(
                              color: p.amountInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// A 48 px button in a field's label row.
class FieldAction extends StatelessWidget {
  const FieldAction({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: label,
      icon: Icon(icon, size: 22),
      color: context.palette.accent,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      padding: EdgeInsets.zero,
    );
  }
}
