import 'package:flutter/material.dart';

import '../../../../core/platform/native_phone_service.dart';
import '../../../../core/widgets/app_widgets.dart';

Future<DialSim?> showSimSheet(
  BuildContext context, {
  required List<DialSim> sims,
  String? currentId,
}) {
  var chosen = sims.where((s) => s.id == currentId).firstOrNull;
  return showAppSheet<DialSim>(
    context,
    title: 'Choose your EcoCash SIM',
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          for (final sim in sims)
            ChoiceTile(
              title: sim.label,
              detail: sim.carrier.isEmpty ? null : sim.carrier,
              icon: Icons.sim_card_outlined,
              isSelected: sim == chosen,
              onTap: () => setState(() => chosen = sim),
            ),
          ElevatedButton(
            onPressed: chosen == null
                ? null
                : () => Navigator.pop(context, chosen),
            child: Text(
              chosen == null ? 'Choose a SIM' : 'Use ${chosen!.label}',
            ),
          ),
        ],
      ),
    ),
  );
}

enum DialFallback { settings, openDialer }

/// Shown when the code was not dialled. The phone app opens only if asked for.
Future<DialFallback?> showNotDialledSheet(
  BuildContext context, {
  required DialFailure failure,
}) {
  final isPermission = failure == DialFailure.permissionDenied;
  return showAppSheet<DialFallback>(
    context,
    title: isPermission ? 'Phone permission is off' : 'Couldn’t dial',
    subtitle: isPermission ? 'Allow it to dial from here.' : null,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (isPermission)
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, DialFallback.settings),
            icon: const Icon(Icons.settings_rounded, size: 20),
            label: const Text('Open Settings'),
          ),
        OutlinedButton(
          onPressed: () => Navigator.pop(context, DialFallback.openDialer),
          child: const Text('Open phone dialler'),
        ),
      ],
    ),
  );
}
