import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/shortcode_method.dart';

/// The four transaction types, always in the same order and the same place.
class ActionSelector extends StatelessWidget {
  const ActionSelector({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final ShortcodeMethod selected;
  final ValueChanged<ShortcodeMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    const methods = ShortcodeMethod.values;
    return Column(
      spacing: 10,
      children: [
        for (var i = 0; i < methods.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                for (final method in methods.skip(i).take(2))
                  Expanded(
                    child: _ActionTile(
                      method: method,
                      active: method == selected,
                      onTap: () => onChanged(method),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.method,
    required this.active,
    required this.onTap,
  });

  final ShortcodeMethod method;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final foreground = active ? Colors.white : p.ink;
    final muted = active ? const Color(0xFFC9D6D1) : p.muted;
    final radius = BorderRadius.circular(12);

    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? p.card : p.panel,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            // The dark fills are close, and the wrong type dials a wrong code.
            color: !active
                ? p.line
                : Theme.of(context).brightness == Brightness.dark
                ? AppPalette.lime
                : p.cardLine,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(
                        method.icon,
                        size: 22,
                        color: active ? AppPalette.lime : p.accent,
                      ),
                      ExcludeSemantics(
                        child: Text(
                          method.menuCode,
                          style: TextStyle(
                            color: muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        method.title,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        method.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
