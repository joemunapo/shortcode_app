import 'package:flutter/material.dart';

import 'core/app_scope.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/lock_gate.dart';
import 'features/day/presentation/day_page.dart';
import 'features/ledger/presentation/activity_page.dart';
import 'features/settings/settings_page.dart';
import 'features/shortcode/presentation/screens/shortcode_screen.dart';
import 'features/shortcode/presentation/widgets/brand_bar.dart';

enum _Tab {
  dial('Dial', Icons.phone_outlined, Icons.phone_rounded),
  activity('Activity', Icons.list_rounded, Icons.list_rounded),
  day('Day', Icons.calendar_today_outlined, Icons.calendar_today_rounded),
  settings('Settings', Icons.tune_rounded, Icons.tune_rounded);

  const _Tab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The dialler is always the first screen. The other tabs are built the first
/// time they are opened.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _dialler = GlobalKey<ShortcodeScreenState>();
  final _activity = GlobalKey<ActivityPageState>();
  final _pages = GlobalKey();
  final _opened = {_Tab.dial};
  _Tab _tab = _Tab.dial;
  late final ValueNotifier<RepeatRequest?> _repeat;

  @override
  void initState() {
    super.initState();
    _repeat = AppScope.read(context).repeatRequest..addListener(_onRepeat);
  }

  @override
  void dispose() {
    _repeat.removeListener(_onRepeat);
    super.dispose();
  }

  void _onRepeat() {
    final request = _repeat.value;
    if (request == null) return;
    _repeat.value = null;
    _select(_Tab.dial);
    _dialler.currentState?.prepare(request.method, request.target);
  }

  void _select(_Tab tab) {
    if (tab == _tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
  }

  void _review() {
    _select(_Tab.activity);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _activity.currentState?.showReview(),
    );
  }

  Widget _page(_Tab tab) => switch (tab) {
    _Tab.dial => ShortcodeScreen(key: _dialler),
    _Tab.activity => LockGate(child: ActivityPage(key: _activity)),
    _Tab.day => LockGate(child: DayPage(onReview: _review)),
    _Tab.settings => const SettingsPage(),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasRail = MediaQuery.sizeOf(context).width >= AppLayout.railWidth;
    final pages = IndexedStack(
      key: _pages,
      index: _tab.index,
      sizing: StackFit.expand,
      children: [
        for (final tab in _Tab.values)
          TickerMode(
            enabled: tab == _tab,
            child: _opened.contains(tab) ? _page(tab) : const SizedBox.shrink(),
          ),
      ],
    );
    return AnnotatedRegion(
      value: AppTheme.overlayStyle(Theme.of(context).brightness),
      child: PopScope(
        canPop: _tab == _Tab.dial,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _select(_Tab.dial);
        },
        child: Scaffold(
          body: hasRail
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Rail(selected: _tab, onSelected: _select),
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeLeft: true,
                        child: pages,
                      ),
                    ),
                  ],
                )
              : pages,
          bottomNavigationBar: hasRail
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: p.line)),
                  ),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.4,
                    child: NavigationBar(
                      selectedIndex: _tab.index,
                      onDestinationSelected: (i) => _select(_Tab.values[i]),
                      destinations: [
                        for (final tab in _Tab.values)
                          NavigationDestination(
                            icon: Icon(tab.icon),
                            selectedIcon: Icon(tab.selectedIcon),
                            label: tab.label,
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

/// Navigation beside the content: icons over labels, or a full list when the
/// screen is wide.
class _Rail extends StatelessWidget {
  const _Rail({required this.selected, required this.onSelected});

  final _Tab selected;
  final ValueChanged<_Tab> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isWide = MediaQuery.sizeOf(context).width >= 1000;
    final isShort = MediaQuery.sizeOf(context).height < 480;
    return Material(
      color: p.panel,
      shape: Border(right: BorderSide(color: p.line)),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: isWide ? 208 : 92,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isShort)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 22),
                    child: isWide
                        ? Row(
                            children: [
                              const BrandMark(size: 36),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Shortcode',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          )
                        : const Center(child: BrandMark(size: 40)),
                  ),
                for (final tab in _Tab.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _item(context, tab, isWide),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, _Tab tab, bool isWide) {
    final p = context.palette;
    final isSelected = tab == selected;
    final color = isSelected ? p.accent : p.muted;
    final icon = Icon(
      isSelected ? tab.selectedIcon : tab.icon,
      color: color,
      size: 23,
    );
    final label = Text(
      tab.label,
      maxLines: 1,
      style: TextStyle(
        color: color,
        fontSize: isWide ? 15 : 12,
        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? p.accentSoft : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => onSelected(tab),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isWide ? 14 : 4,
              vertical: isWide ? 14 : 9,
            ),
            child: isWide
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 13),
                      Expanded(child: label),
                    ],
                  )
                : Column(
                    children: [
                      icon,
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, child: label),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
