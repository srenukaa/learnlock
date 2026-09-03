import 'package:flutter/services.dart';

class InstalledApp {
  const InstalledApp({required this.packageName, required this.label});

  final String packageName;
  final String label;

  factory InstalledApp.fromMap(Object? raw) {
    final map = raw as Map<Object?, Object?>;
    return InstalledApp(
      packageName: map['packageName'] as String,
      label: map['label'] as String,
    );
  }
}

abstract class NativeActions {
  Future<List<InstalledApp>> getInstalledApps();
  Future<String?> getAppIcon(String packageName);
  Future<bool> hasUsageAccess();
  Future<void> openUsageAccessSettings();
  Future<bool> canDrawOverlays();
  Future<void> openOverlaySettings();
  Future<bool> isIgnoringBatteryOptimizations();
  Future<void> requestIgnoreBatteryOptimizations();
  Future<void> startMonitoring(Set<String> packages);
  Future<void> setLockedPackages(Set<String> packages);
  Future<void> grantUnlock(String packageName, int durationMs);
  Future<bool> isUnlocked(String packageName);
  Future<int> getUnlockUntil(String packageName);
  Future<bool> isMonitoringActive();
  Future<int> getLockedUsageTodayMinutes();
  Future<void> launchApp(String packageName);
  Future<void> goHome();
  Future<bool> hasNotificationPermission();
  Future<void> requestNotificationPermission();
  Future<void> openNotificationSettings();
}

class NativeBridge implements NativeActions {
  static const _channel = MethodChannel('com.learnlock/native');

  Future<Object?> _invoke(String method, [Map<String, Object?> args = const {}]) {
    return _channel.invokeMethod(method, args);
  }

  @override
  Future<List<InstalledApp>> getInstalledApps() async {
    final raw = await _invoke('getInstalledApps') as List<Object?>? ?? [];
    return raw.map(InstalledApp.fromMap).toList();
  }

  @override
  Future<String?> getAppIcon(String packageName) async {
    final result = await _invoke('getAppIcon', {'packageName': packageName});
    return result as String?;
  }

  @override
  Future<bool> hasUsageAccess() async => await _invoke('hasUsageAccess') as bool? ?? false;

  @override
  Future<void> openUsageAccessSettings() => _invoke('openUsageAccessSettings');

  @override
  Future<bool> canDrawOverlays() async => await _invoke('canDrawOverlays') as bool? ?? false;

  @override
  Future<void> openOverlaySettings() => _invoke('openOverlaySettings');

  @override
  Future<bool> isIgnoringBatteryOptimizations() async =>
      await _invoke('isIgnoringBatteryOptimizations') as bool? ?? false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() =>
      _invoke('requestIgnoreBatteryOptimizations');

  @override
  Future<void> startMonitoring(Set<String> packages) =>
      _invoke('startMonitoring', {'lockedPackages': packages.toList()});

  @override
  Future<void> setLockedPackages(Set<String> packages) =>
      _invoke('setLockedPackages', {'lockedPackages': packages.toList()});

  @override
  Future<void> grantUnlock(String packageName, int durationMs) =>
      _invoke('grantUnlock', {'packageName': packageName, 'durationMs': durationMs});

  @override
  Future<bool> isUnlocked(String packageName) async =>
      await _invoke('isUnlocked', {'packageName': packageName}) as bool? ?? false;

  @override
  Future<int> getUnlockUntil(String packageName) async =>
      (await _invoke('getUnlockUntil', {'packageName': packageName}) as int?) ?? 0;

  @override
  Future<bool> isMonitoringActive() async =>
      await _invoke('isMonitoringActive') as bool? ?? false;

  @override
  Future<int> getLockedUsageTodayMinutes() async =>
      (await _invoke('getLockedUsageTodayMinutes') as int?) ?? 0;

  @override
  Future<void> launchApp(String packageName) =>
      _invoke('launchApp', {'packageName': packageName});

  @override
  Future<void> goHome() => _invoke('goHome');

  @override
  Future<bool> hasNotificationPermission() async =>
      await _invoke('hasNotificationPermission') as bool? ?? true;

  @override
  Future<void> requestNotificationPermission() =>
      _invoke('requestNotificationPermission');

  @override
  Future<void> openNotificationSettings() =>
      _invoke('openNotificationSettings');
}
