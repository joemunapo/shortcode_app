import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

const tabularFigures = [FontFeature.tabularFigures()];

/// A bordered surface.
class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    super.key,
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Semantics(
              header: true,
              child: Text(text, style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Large title of a main tab, with one optional action.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

enum Tone { good, neutral, warning, danger }

(Color, Color) toneColors(BuildContext context, Tone tone) {
  final p = context.palette;
  return switch (tone) {
    Tone.good => (p.accentSoft, p.accent),
    Tone.neutral => (p.raised, p.muted),
    Tone.warning => (p.warningSoft, p.warning),
    Tone.danger => (p.dangerSoft, p.danger),
  };
}

class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    required this.icon,
    required this.tone,
    super.key,
  });

  final String label;
  final IconData icon;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 11, 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short message inside a screen.
class Notice extends StatelessWidget {
  const Notice(
    this.text, {
    this.title,
    this.icon = Icons.error_outline_rounded,
    this.tone = Tone.warning,
    this.action,
    super.key,
  });

  final String text;
  final String? title;
  final IconData icon;
  final Tone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = toneColors(context, tone);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: foreground),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      if (title != null)
                        TextSpan(
                          text: '$title ',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      TextSpan(text: text),
                    ],
                  ),
                  style: TextStyle(
                    color: foreground,
                    fontSize: 14,
                    height: 1.42,
                  ),
                ),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small print, with an optional icon.
class FinePrint extends StatelessWidget {
  const FinePrint(this.text, {this.icon, this.align, super.key});

  final String text;
  final IconData? icon;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    final body = Text(
      text,
      textAlign: align,
      style: Theme.of(context).textTheme.bodySmall,
    );
    if (icon == null) return body;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: context.palette.muted),
        const SizedBox(width: 9),
        Expanded(child: body),
      ],
    );
  }
}

/// One figure in a table: a label, an optional explanation and a value.
class FigureRow extends StatelessWidget {
  const FigureRow(
    this.label,
    this.value, {
    this.detail,
    this.isStrong = false,
    this.color,
    this.isLast = false,
    super.key,
  });

  final String label;
  final String value;
  final String? detail;
  final bool isStrong;
  final Color? color;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: isLast ? null : Border(bottom: BorderSide(color: p.line)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: isStrong ? p.ink : p.muted,
                        fontSize: 15,
                        fontWeight: isStrong
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail!,
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.6,
                ),
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: color ?? p.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FigureTile extends StatelessWidget {
  const FigureTile(this.label, this.value, {this.detail, super.key});

  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: p.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: p.ink,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
          if (detail != null)
            Text(detail!, style: TextStyle(color: p.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Two or more choices side by side. They stack when large text needs it.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    required this.options,
    required this.isSelected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> options;
  final bool Function(T value) isSelected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    Widget segment(T value, String label) {
      final selected = isSelected(value);
      return Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? p.segment : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: () => onChanged(value),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? p.ink : p.muted,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final segments = [
      for (final MapEntry(:key, :value) in options.entries) segment(key, value),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(14),
      ),
      child: scale > 1.4
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: segments,
            )
          : Row(children: [for (final s in segments) Expanded(child: s)]),
    );
  }
}

/// A choice in a short list, such as a SIM or a recipient.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    required this.title,
    required this.isSelected,
    required this.onTap,
    this.detail,
    this.icon,
    this.trailing,
    super.key,
  });

  final String title;
  final String? detail;
  final IconData? icon;
  final String? trailing;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onTap != null;
    return Semantics(
      selected: isSelected,
      button: true,
      enabled: enabled,
      child: Material(
        color: isSelected ? p.accentSoft : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isSelected ? p.accent : p.fieldLine,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: p.accent, size: 24),
                  const SizedBox(width: 13),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: enabled ? p.ink : p.muted,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                      if (detail != null)
                        Text(
                          detail!,
                          style: TextStyle(color: p.muted, fontSize: 13),
                        ),
                    ],
                  ),
                ),
                if (trailing != null)
                  Text(
                    trailing!,
                    style: TextStyle(
                      color: p.ink,
                      fontWeight: FontWeight.w800,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                if (isSelected) ...[
                  const SizedBox(width: 10),
                  Icon(Icons.check_rounded, color: p.accent, size: 22),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled text box for money, names and references.
class FormFieldBox extends StatelessWidget {
  const FormFieldBox({
    required this.controller,
    required this.label,
    this.hint,
    this.helper,
    this.error,
    this.isMoney = false,
    this.autofocus = false,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final String? error;
  final bool isMoney;
  final bool autofocus;
  final int maxLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              color: p.ink,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            maxLines: maxLines,
            maxLength: maxLength,
            onChanged: onChanged,
            keyboardType:
                keyboardType ??
                (isMoney
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : null),
            textCapitalization: textCapitalization,
            style: TextStyle(
              color: p.ink,
              fontSize: isMoney ? 26 : 16,
              fontWeight: isMoney ? FontWeight.w800 : FontWeight.w500,
              fontFeatures: tabularFigures,
            ),
            decoration: InputDecoration(
              hintText: hint,
              counterText: '',
              errorText: error,
              errorMaxLines: 3,
              helperText: helper,
              helperMaxLines: 3,
              helperStyle: TextStyle(color: p.muted, fontSize: 13),
              prefixIcon: isMoney
                  ? Padding(
                      padding: const EdgeInsets.only(left: 15, right: 10),
                      child: Text(
                        'USD',
                        style: TextStyle(
                          color: p.muted,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : null,
              prefixIconConstraints: const BoxConstraints(),
            ),
          ),
        ),
      ],
    );
  }
}

/// A pushed page with a back button and one column of content.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.title,
    required this.children,
    this.actions = const [],
    this.gap = 14,
    this.maxWidth = AppLayout.maxContentWidth,
    super.key,
  });

  final String title;
  final double maxWidth;
  final List<Widget> actions;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: Theme.of(context).textTheme.titleLarge),
        titleSpacing: 0,
        actions: actions,
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        top: false,
        child: ContentList(
          gap: gap,
          topPadding: 6,
          maxWidth: maxWidth,
          children: children,
        ),
      ),
    );
  }
}

/// A scrolling column, centred and capped on wide screens.
class ContentList extends StatelessWidget {
  const ContentList({
    required this.children,
    this.gap = 14,
    this.topPadding = 12,
    this.maxWidth = AppLayout.maxContentWidth,
    super.key,
  });

  final List<Widget> children;
  final double gap;
  final double topPadding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, topPadding, 16, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Opens a sheet that stays above the keyboard and scrolls when text is large.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget Function(BuildContext context) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    constraints: const BoxConstraints(maxWidth: AppLayout.maxContentWidth),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontSize: 22),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: context.palette.muted,
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              builder(context),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final agreed = await showAppSheet<bool>(
    context,
    title: title,
    subtitle: message,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
  return agreed ?? false;
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// An icon, a heading, one line at most and one button.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    required this.action,
    required this.onAction,
    this.line,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? line;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 40, color: p.accent),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (line != null) ...[
          const SizedBox(height: 4),
          Text(
            line!,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 15),
          ),
        ],
        const SizedBox(height: 18),
        ElevatedButton(onPressed: onAction, child: Text(action)),
      ],
    );
  }
}

/// A pill in a wrapping row of filters or types.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    required this.label,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = StadiumBorder(
      side: BorderSide(color: isSelected ? p.accent : p.line),
    );
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? p.accentSoft : p.panel,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? p.accent : p.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two columns when there is room, otherwise one after the other.
class TwoPane extends StatelessWidget {
  const TwoPane({required this.first, required this.second, super.key});

  final List<Widget> first;
  final List<Widget> second;

  @override
  Widget build(BuildContext context) {
    Widget column(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: children,
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth < AppLayout.twoPaneWidth - 40
          ? column([...first, ...second])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 20,
              children: [
                Expanded(flex: 11, child: column(first)),
                Expanded(flex: 10, child: column(second)),
              ],
            ),
    );
  }
}
