import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/installed_app.dart';

/// Calls into the Android side (MainActivity.kt).
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('focus_flow/native');

  /// Invokes [method], logging instead of throwing when the platform side
  /// fails or does not exist (non-Android platforms, tests).
  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      debugPrint("Native call '$method' failed: ${e.message}");
    } on MissingPluginException {
      debugPrint("Native call '$method' is not available on this platform.");
    }
    return null;
  }

  // Request Usage Stats Permission (Android)
  static Future<void> requestUsageStatsPermission() => _invoke('requestUsageStatsPermission');

  // Request Overlay Permission (Android) for jumping back to app
  static Future<void> requestOverlayPermission() => _invoke('requestOverlayPermission');

  static Future<void> requestAccessibilityPermission() => _invoke('requestAccessibilityPermission');

  /// This app's system info page, where Android 13+ allows restricted settings.
  static Future<void> openAppInfo() => _invoke('openAppInfo');

  /// Which permissions are granted: accessibility, overlay, usage, battery.
  /// Empty where the platform side is missing.
  static Future<Map<String, bool>> getPermissionStatus() async =>
      Map<String, bool>.from(await _invoke<Map<dynamic, dynamic>>('getPermissionStatus') ?? const {});

  /// Hands the native blocker everything it needs to work without this app running.
  static Future<void> syncRules(String rulesJson) => _invoke('syncRules', rulesJson);

  /// Today's use by always-on list id.
  static Future<Map<String, ({int seconds, int opens})>> getUsage() async {
    final usage = await _invoke<Map<dynamic, dynamic>>('getUsage') ?? const {};
    return {
      for (final MapEntry(:key, :value) in usage.entries)
        key as String: (seconds: value[0] as int, opens: value[1] as int),
    };
  }

  /// The time blocking goes by; see BlockClock.kt. Null off Android.
  static Future<({int millis, bool isTampered})?> getClock() async {
    final clock = await _invoke<Map<dynamic, dynamic>>('getClock');
    return clock == null ? null : (millis: clock['millis'] as int, isTampered: clock['isTampered'] as bool);
  }

  static Future<void> openDateSettings() => _invoke('openDateSettings');

  /// What a Quick Settings tile asked for, once: 'focus', 'wholePhone' or null.
  static Future<String?> takeLaunchAction() => _invoke('takeLaunchAction');

  // Request Battery Optimization Ignore Permission (Android)
  static Future<void> requestBatteryOptimizationPermission() => _invoke('requestBatteryOptimizationPermission');

  /// Launchable apps on this device; empty where the platform side is missing.
  static Future<List<InstalledApp>> getInstalledApps() async {
    final apps = await _invoke<List<dynamic>>('getInstalledApps');
    return [
      for (final app in apps ?? const [])
        InstalledApp(name: app['name'] as String, packageName: app['packageName'] as String),
    ];
  }

  /// Starts or updates the foreground blocking service.
  /// While [resting] the service keeps running but blocks nothing.
  static Future<void> startPersistentService(List<String> blockedApps, int remainingSeconds, {bool resting = false}) {
    return _invoke('startService', {
      'blockedApps': blockedApps,
      'remainingSeconds': remainingSeconds,
      'resting': resting,
    });
  }

  // Stop the persistent service
  static Future<void> stopPersistentService() => _invoke('stopService');
}
