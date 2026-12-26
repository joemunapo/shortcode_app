import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_widgets.dart';

/// The parts of a USSD code that came from the form, for highlighting.
class CodePreview {
  const CodePreview(this.code, {this.target = '', this.amount = ''});

  final String code;
  final String target;
  final String amount;
}

/// USSD preview and the one button that sends it.
class DialDock extends StatelessWidget {
  const DialDock({
    required this.preview,
    required this.isValid,
    required this.isBusy,
    required this.onDial,
    this.hasPhoneLine = true,
    this.simLabel,
    this.onChangeSim,
    this.error,
    this.warning,
    this.isCompact = false,
    this.isPanel = false,
    super.key,
  });

  final CodePreview preview;
  final bool isValid;
  final bool isBusy;
  final VoidCallback onDial;
  final bool hasPhoneLine;
  final String? simLabel;
  final VoidCallback? onChangeSim;
  final String? error;
  final String? warning;

  /// One row, for when the keyboard leaves little room.
  final bool isCompact;

  /// A card beside the form instead of a bar at the bottom.
  final bool isPanel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final button = ElevatedButton.icon(
      onPressed: isValid && !isBusy ? onDial : null,
      style: isCompact
          ? ElevatedButton.styleFrom(minimumSize: const Size(0, 52))
          : null,
      icon: const Icon(Icons.phone_rounded, size: 21),
      label: Text(isBusy ? 'Dialling…' : 'Dial EcoCash'),
    );
    final message = error ?? warning;
    final messageText = message == null
        ? null
        : Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(
                color: error != null ? p.danger : p.warning,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          );

    final Widget content;
    if (isCompact && hasPhoneLine) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ?messageText,
          Row(
            spacing: 12,
            children: [
              Expanded(child: _code(context, 17)),
              button,
            ],
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _heading(context),
          _code(context, isPanel ? 22 : 20),
          if (messageText != null) ...[const SizedBox(height: 6), messageText],
          SizedBox(height: isPanel ? 18 : 10),
          if (hasPhoneLine)
            button
          else
            const Notice(
              'Use a phone with your EcoCash SIM.',
              title: 'This device can’t dial.',
              icon: Icons.tablet_android_rounded,
              tone: Tone.neutral,
            ),
        ],
      );
    }

    if (isPanel) {
      return Panel(padding: const EdgeInsets.all(18), child: content);
    }
    return Material(
      color: p.panel,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: p.line),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppLayout.maxContentWidth,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, isCompact ? 8 : 4, 16, 10),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context) {
    final muted = context.palette.muted;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'USSD preview',
              style: TextStyle(
                color: muted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (simLabel != null && hasPhoneLine) ...[
            Icon(Icons.sim_card_outlined, size: 16, color: muted),
            const SizedBox(width: 6),
            Text(simLabel!, style: TextStyle(color: muted, fontSize: 13)),
            if (onChangeSim != null)
              TextButton(
                onPressed: onChangeSim,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.only(left: 10),
                  textStyle: const TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Change'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _code(BuildContext context, double size) {
    final p = context.palette;
    TextSpan part(String text, [Color? background, Color? color]) => TextSpan(
      text: text,
      style: TextStyle(backgroundColor: background, color: color),
    );

    // The code always ends in `*target*amount#`.
    final suffix = '*${preview.target}*${preview.amount}#';
    final canMark =
        isValid && preview.target.isNotEmpty && preview.code.endsWith(suffix);
    final spans = canMark
        ? [
            part(
              preview.code.substring(0, preview.code.length - suffix.length),
            ),
            part('*'),
            part(preview.target, p.accentSoft, p.accent),
            part('*'),
            part(preview.amount, p.amount, p.amountInk),
            part('#'),
          ]
        : [part(preview.code)];
    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(
        color: isValid ? p.ink : p.muted,
        fontSize: size,
        height: 1.5,
        fontWeight: FontWeight.w700,
        fontFamily: 'monospace',
      ),
    );
  }
}
