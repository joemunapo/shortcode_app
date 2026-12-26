import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({this.size = 34, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.card,
          border: Border.all(color: p.cardLine),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(
          Icons.tag_rounded,
          size: size * 0.62,
          color: AppPalette.lime,
        ),
      ),
    );
  }
}

class BrandBar extends StatelessWidget {
  const BrandBar({required this.onImport, super.key});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const BrandMark(),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Shortcode',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onImport,
          icon: const Icon(Icons.move_to_inbox_rounded, size: 19),
          label: const Text('Import SMS'),
        ),
      ],
    );
  }
}
