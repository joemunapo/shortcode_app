import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shortcode/domain/shortcode_builder.dart';

/// Preferences only. Amounts, balances and shifts live in the encrypted
/// ledger, not here.
class AppSettings extends ChangeNotifier {
  static const _cashInMaxKey = 'cash_in_max_usd';
  static const _themeKey = 'theme_mode';
  static const _hideBalanceKey = 'hide_balance';
  static const _appLockKey = 'app_lock';
  static const _simIdKey = 'dial_sim_id';
  static const _simLabelKey = 'dial_sim_label';
  static const _shopKey = 'shop_name';
  static const _cashierKey = 'cashier_name';
  static const _keepMonthsKey = 'keep_months';
  // Dismissing the card is a preference. Only the encrypted inbox cursor
  // records consent, so restoring preferences cannot enable SMS access.
  static const _importSetupKey = 'import_setup_dismissed';
  static const _lowFloatKey = 'low_float_usd';

  static const highestCashInMax = 99999;
  static const keepOptions = [3, 6, 12, 24];

  Future<void>? _loading;
  bool _isLoaded = false;
  int _cashInMaxUsd = ShortcodeBuilder.defaultCashInMaxUsd;
  ThemeMode _themeMode = ThemeMode.system;
  bool _hideBalance = false;
  bool _appLock = false;
  String? _simId;
  String? _simLabel;
  String _shop = '';
  String _cashier = '';
  int _keepMonths = 12;
  bool _importSetupDismissed = false;
  int? _lowFloatUsd;

  bool get isLoaded => _isLoaded;
  int get cashInMaxUsd => _cashInMaxUsd;
  ThemeMode get themeMode => _themeMode;
  bool get hideBalance => _hideBalance;
  bool get appLock => _appLock;
  String? get simId => _simId;
  String? get simLabel => _simLabel;
  String get shop => _shop;
  String get cashier => _cashier;
  int get keepMonths => _keepMonths;
  bool get showImportSetup => _isLoaded && !_importSetupDismissed;
  int? get lowFloatUsd => _lowFloatUsd;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final max = prefs.getInt(_cashInMaxKey);
    if (max != null && isValidCashInMax(max)) _cashInMaxUsd = max;
    _themeMode =
        ThemeMode.values.asNameMap()[prefs.getString(_themeKey)] ??
        ThemeMode.system;
    _hideBalance = prefs.getBool(_hideBalanceKey) ?? false;
    _appLock = prefs.getBool(_appLockKey) ?? false;
    _simId = prefs.getString(_simIdKey);
    _simLabel = prefs.getString(_simLabelKey);
    _shop = prefs.getString(_shopKey) ?? '';
    _cashier = prefs.getString(_cashierKey) ?? '';
    final months = prefs.getInt(_keepMonthsKey);
    if (keepOptions.contains(months)) _keepMonths = months!;
    _importSetupDismissed = prefs.getBool(_importSetupKey) ?? false;
    _lowFloatUsd = prefs.getInt(_lowFloatKey);
    _isLoaded = true;
    notifyListeners();
  }

  static bool isValidCashInMax(int usd) => usd >= 1 && usd <= highestCashInMax;

  Future<void> _set(String key, Object? value) async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await switch (value) {
      null => prefs.remove(key),
      int() => prefs.setInt(key, value),
      bool() => prefs.setBool(key, value),
      _ => prefs.setString(key, value as String),
    };
  }

  Future<void> setCashInMaxUsd(int usd) {
    if (!isValidCashInMax(usd)) {
      throw ArgumentError.value(usd, 'usd', 'Out of range');
    }
    _cashInMaxUsd = usd;
    return _set(_cashInMaxKey, usd);
  }

  Future<void> setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    return _set(_themeKey, mode.name);
  }

  Future<void> setHideBalance(bool hide) {
    _hideBalance = hide;
    return _set(_hideBalanceKey, hide);
  }

  Future<void> setAppLock(bool on) {
    _appLock = on;
    return _set(_appLockKey, on);
  }

  Future<void> setSim(String id, String label) async {
    _simId = id;
    _simLabel = label;
    await _set(_simIdKey, id);
    await _set(_simLabelKey, label);
  }

  Future<void> setShopAndCashier(String shop, String cashier) async {
    _shop = shop.trim();
    _cashier = cashier.trim();
    await _set(_shopKey, _shop);
    await _set(_cashierKey, _cashier);
  }

  Future<void> setKeepMonths(int months) {
    _keepMonths = months;
    return _set(_keepMonthsKey, months);
  }

  Future<void> dismissImportSetup() async {
    await load();
    if (_importSetupDismissed) return;
    _importSetupDismissed = true;
    await _set(_importSetupKey, true);
  }

  Future<void> setLowFloatUsd(int? usd) {
    _lowFloatUsd = usd;
    return _set(_lowFloatKey, usd);
  }
}
