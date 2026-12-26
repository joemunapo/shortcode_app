import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_shell.dart';
import 'core/app_scope.dart';
import 'core/platform/native_phone_service.dart';
import 'core/platform/secure_store.dart';
import 'core/platform/sms_inbox.dart';
import 'core/theme/app_theme.dart';
import 'features/ledger/data/ledger_store.dart';
import 'features/ledger/presentation/import_page.dart';
import 'features/settings/app_settings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const ShortcodeApp());
}

class ShortcodeApp extends StatefulWidget {
  const ShortcodeApp({this.services, super.key});

  /// Replaced in tests.
  final AppServices? services;

  @override
  State<ShortcodeApp> createState() => _ShortcodeAppState();
}

class _ShortcodeAppState extends State<ShortcodeApp>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final AppServices _services =
      widget.services ??
      AppServices(
        settings: AppSettings(),
        ledger: LedgerStore(const NativeSecureStore()),
        phone: const NativePhoneService(),
        inbox: const SmsInbox(),
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _services.phone.onSharedText(_openSharedText);
    unawaited(_load());
    WidgetsBinding.instance.addPostFrameCallback((_) => _openSharedText());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _services.phone.onSharedText(null);
    _services.automatic?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await _services.settings.load();
    await _services.ledger.purgeOlderThan(_services.settings.keepMonths);
    if (!mounted) return;
    final sync = _services.automatic;
    if (sync == null || !sync.enabled) return;
    // An existing consent carries over. Never offer setup again on revocation.
    await _services.settings.dismissImportSetup();
    if (mounted) await sync.refresh();
  }

  /// Text shared from an SMS app only fills in the import page.
  Future<void> _openSharedText() async {
    final text = await _services.phone.takeSharedText();
    final context = _navigator.currentContext;
    if (text == null || context == null || !context.mounted) return;
    await openImport(context, text: text, isShared: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _services.lock.appLeft();
    if (state == AppLifecycleState.resumed) {
      final lock = _services.lock;
      final wasLocked = lock.isLocked;
      lock.appReturned();
      unawaited(_services.automatic?.refresh());
      if (!wasLocked && lock.isLocked) {
        // Menus and sheets sit above the page that hides locked records.
        _navigator.currentState?.popUntil((route) => route is! PopupRoute);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: _services,
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'Shortcode',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: AppScope.of(context).settings.themeMode,
          home: const AppShell(),
        ),
      ),
    );
  }
}
