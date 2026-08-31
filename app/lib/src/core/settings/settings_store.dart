// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  SettingsStore();

  static const defaultBackendUrl = 'http://192.168.137.1:8000';
  static const defaultUnlockSeconds = 900;
  static const lowStockThreshold = 15;

  /// Debug timer for testing: 2 minutes — fast lock/unlock cycles.
  static const debugUnlockSeconds = 120;
  static const debugUnlockMinutes = 2;

  static const _kThemeMode = 'theme_mode';
  static const _kUnlockSeconds = 'unlock_seconds';
  static const _kOnboarded = 'onboarded';
  static const _kBackendUrl = 'backend_url';
  static const _kDebugMode = 'debug_mode';
  static const _kUserName = 'user_name';
  static const _kDifficultyReminder = 'difficulty_reminder';

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  // In-memory cache so redirect sees onboarded immediately after setOnboarded()
  // without waiting for platform channel round-trip. Survives for the lifetime
  // of this SettingsStore instance (which is a singleton via Provider).
  bool? _cachedOnboarded;

  /// Notifier that GoRouter listens to via `refreshListenable`. Incremented
  /// whenever onboarded state changes so GoRouter re-evaluates `redirect`.
  final ValueNotifier<int> routerRefresh = ValueNotifier<int>(0);

  Future<ThemeMode> themeMode() async {
    final value = await _prefs.getString(_kThemeMode);
    return switch (value) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) => _prefs.setString(_kThemeMode, mode.name);

  /// Raw stored value (user slider). Use [effectiveUnlockSeconds] for enforcement.
  Future<int> unlockSeconds() async =>
      await _prefs.getInt(_kUnlockSeconds) ?? defaultUnlockSeconds;

  Future<void> setUnlockSeconds(int seconds) => _prefs.setInt(_kUnlockSeconds, seconds);

  /// Debug toggle — when true, unlock duration is forced to 2 min for testing.
  Future<bool> debugMode() async => await _prefs.getBool(_kDebugMode) ?? false;

  Future<void> setDebugMode(bool enabled) => _prefs.setBool(_kDebugMode, enabled);

  /// Effective duration the lock screens grant: debug overrides user setting.
  Future<int> effectiveUnlockSeconds() async {
    if (await debugMode()) return debugUnlockSeconds;
    return unlockSeconds();
  }

  Future<bool> onboarded() async {
    if (_cachedOnboarded != null) return _cachedOnboarded!;
    final v = await _prefs.getBool(_kOnboarded) ?? false;
    _cachedOnboarded = v;
    return v;
  }

  /// Synchronous fast-path for GoRouter redirect after in-memory write.
  bool get onboardedSync => _cachedOnboarded ?? false;

  bool get hasCachedOnboarded => _cachedOnboarded != null;

  Future<void> setOnboarded() async {
    _cachedOnboarded = true;
    // Notify GoRouter immediately (synchronously) so redirect sees `true`
    // even before the platform write completes.
    routerRefresh.value++;
    print('✅ SettingsStore.setOnboarded: cached=true refresh=${routerRefresh.value}');
    await _prefs.setBool(_kOnboarded, true);
    print('✅ SettingsStore.setOnboarded: persisted to disk');
  }

  /// For tests / debug: clear in-memory cache so next onboarded() re-reads disk.
  void clearCache() {
    _cachedOnboarded = null;
    routerRefresh.value++;
  }

  Future<String> backendUrl() async =>
      await _prefs.getString(_kBackendUrl) ?? defaultBackendUrl;

  Future<void> setBackendUrl(String url) => _prefs.setString(_kBackendUrl, url);

  Future<String> userName() async => await _prefs.getString(_kUserName) ?? '';

  Future<void> setUserName(String name) =>
      _prefs.setString(_kUserName, name.trim());

  Future<bool> difficultyReminder() async =>
      await _prefs.getBool(_kDifficultyReminder) ?? true;

  Future<void> setDifficultyReminder(bool enabled) =>
      _prefs.setBool(_kDifficultyReminder, enabled);
}
