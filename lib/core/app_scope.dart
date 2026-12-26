import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../features/ledger/data/automatic_import.dart';
import '../features/ledger/data/ledger_store.dart';
import 'platform/sms_inbox.dart';
import '../features/settings/app_settings.dart';
import '../features/shortcode/domain/shortcode_method.dart';
import 'platform/native_phone_service.dart';

/// Whether private screens and balances are open. Never in the way of dialling.
class PrivacyLock extends ChangeNotifier {
  PrivacyLock(this._settings, this._phone, this._now);

  static const _graceAfterLeaving = Duration(minutes: 1);

  static const noDeviceLock = 'NO_DEVICE_LOCK';

  final AppSettings _settings;
  final NativePhoneService _phone;
  final DateTime Function() _now;
  bool _unlocked = false;
  bool? _balanceHiddenNow;
  DateTime? _leftAt;

  bool get isLocked => _settings.appLock && !_unlocked;

  Future<bool> unlock() async {
    if (!isLocked) return true;
    try {
      _unlocked = await _phone.unlock();
    } on PlatformException catch (error) {
      // Removing the phone's own lock already needed its PIN, so records are
      // not shut away for good.
      _unlocked = error.code == noDeviceLock;
    }
    notifyListeners();
    return _unlocked;
  }

  /// Keeps records open after the person just proved it is them.
  void unlockedNow() {
    _unlocked = true;
    notifyListeners();
  }

  /// Follows the Hide balance setting until the person taps Show or Hide.
  bool get isBalanceHidden =>
      isLocked || (_balanceHiddenNow ?? _settings.hideBalance);

  Future<void> showBalance() async {
    if (await unlock()) _setBalanceHidden(false);
  }

  void hideBalance() => _setBalanceHidden(true);

  /// Goes back to what the setting says.
  void followSetting() => _setBalanceHidden(null);

  void _setBalanceHidden(bool? hidden) {
    _balanceHiddenNow = hidden;
    notifyListeners();
  }

  void appLeft() => _leftAt ??= _now();

  void appReturned() {
    final left = _leftAt;
    _leftAt = null;
    if (left == null || _now().difference(left) < _graceAfterLeaving) {
      return;
    }
    _unlocked = false;
    if (_settings.hideBalance) _balanceHiddenNow = null;
    notifyListeners();
  }
}

/// Asks the dialler to open with a recipient filled in. It never dials.
class RepeatRequest {
  const RepeatRequest(this.method, this.target);

  final ShortcodeMethod method;
  final String target;
}

/// The app's shared services.
class AppServices {
  AppServices({
    required this.settings,
    required this.ledger,
    required this.phone,
    SmsInbox? inbox,
  }) : automatic = inbox == null ? null : AutomaticImport(ledger, inbox),
       lock = PrivacyLock(settings, phone, ledger.now);

  final AppSettings settings;
  final LedgerStore ledger;
  final NativePhoneService phone;
  final PrivacyLock lock;
  final AutomaticImport? automatic;
  final repeatRequest = ValueNotifier<RepeatRequest?>(null);

  late final Listenable all = Listenable.merge([
    settings,
    ledger,
    lock,
    automatic,
  ]);
}

/// Gives widgets the services and rebuilds them when settings, records or the
/// lock change.
class AppScope extends InheritedNotifier<Listenable> {
  AppScope({required this.services, required super.child, super.key})
    : super(notifier: services.all);

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  /// For callbacks, where no rebuild is wanted.
  static AppServices read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.services;
}
