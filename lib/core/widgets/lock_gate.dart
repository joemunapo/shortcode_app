import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'app_widgets.dart';

/// Covers private records while App lock is on. The dialler never uses it.
class LockGate extends StatelessWidget {
  const LockGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    if (!services.settings.isLoaded) return const SizedBox.shrink();
    final lock = services.lock;
    if (!lock.isLocked) return child;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Records are locked',
              action: 'Unlock',
              onAction: lock.unlock,
            ),
          ),
        ),
      ),
    );
  }
}
