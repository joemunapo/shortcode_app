import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'app_widgets.dart';

/// Covers private records while App lock is on. The dialler never uses it.
class LockGate extends StatelessWidget {
  const LockGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lock = AppScope.of(context).lock;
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
