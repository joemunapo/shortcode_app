import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/saved_target.dart';

class SavedTargetChips extends StatelessWidget {
  const SavedTargetChips({
    required this.type,
    required this.entries,
    required this.onSelected,
    required this.onLongPress,
    this.selectedValue,
    super.key,
  });

  final TargetType type;
  final List<SavedTarget> entries;
  final ValueChanged<SavedTarget> onSelected;
  final ValueChanged<SavedTarget> onLongPress;
  final String? selectedValue;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Saved & recent · hold to edit',
          style: TextStyle(
            color: context.palette.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final entry in entries) _chip(context, entry)],
        ),
      ],
    );
  }

  Widget _chip(BuildContext context, SavedTarget entry) {
    final p = context.palette;
    final selected = entry.value == selectedValue;
    final label = entry.isNamed
        ? (entry.nickname ?? entry.name)
        : formatTargetValue(type, entry.value);

    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? p.accentSoft : p.panel,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? p.accent : p.line),
        ),
        child: InkWell(
          onTap: () => onSelected(entry),
          onLongPress: () => onLongPress(entry),
          customBorder: const StadiumBorder(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (entry.isNamed) ...[
                  Icon(Icons.star_rounded, size: 16, color: p.accent),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? p.accent : p.ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
