import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';

/// Show the choice on the dialler without blocking a call or opening a sheet.
class AutomaticImportSetup extends StatefulWidget {
  const AutomaticImportSetup({super.key});

  static const disclosure =
      'The Shortcode app reads new EcoCash texts to log payments on your phone.';

  @override
  State<AutomaticImportSetup> createState() => _AutomaticImportSetupState();
}

class _AutomaticImportSetupState extends State<AutomaticImportSetup> {
  bool _busy = false;

  Future<void> _choose(bool allow) async {
    if (_busy) return;
    final services = AppScope.read(context);
    final sync = services.automatic!;
    setState(() => _busy = true);
    try {
      if (!await services.lock.unlock() || !mounted) return;
      if (allow) {
        await sync.enable();
        if (mounted && sync.denied) {
          showMessage(
            context,
            'SMS access denied. You can still paste messages.',
          );
        } else if (mounted && sync.failed) {
          showMessage(context, 'Check automatic import in Settings.');
        }
      }
      await services.settings.dismissImportSetup();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Automatic import',
            style: TextStyle(
              color: AppPalette.onCard,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            AutomaticImportSetup.disclosure,
            style: TextStyle(color: AppPalette.onCardMuted, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppPalette.onCard),
                onPressed: _busy ? null : () => _choose(false),
                child: const Text('Skip'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.lime,
                  foregroundColor: AppPalette.dark.onPrimary,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _busy ? null : () => _choose(true),
                child: const Text('Allow SMS access'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
