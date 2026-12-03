import 'package:flutter/services.dart';

import '../models/app_info.dart';

/// Talks to the native Android side over a MethodChannel to list installed
/// apps, disable/enable them via root (`pm disable-user` / `pm enable`), and
/// launch an app's normal UI (when it has one) via a rooted `am start`.
class RootAppService {
  static const MethodChannel _channel = MethodChannel('app.flutter.cryo/apps');
  static List<AppInfo>? _cache;
  static final Map<String, Uint8List?> _iconCache = {};

  /// Returns the installed-app list, reusing the in-memory cache unless
  /// [useCache] is false. The add-app screen is always opened right after
  /// Home has already fetched a fresh list, so it can reuse that cache
  /// instead of triggering a second full native scan.
  static Future<List<AppInfo>> getInstalledApps({bool useCache = true}) async {
    if (useCache && _cache != null) return _cache!;
    final result = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
    final apps = (result ?? []).map((e) => AppInfo.fromMap(e as Map<dynamic, dynamic>)).toList();
    _cache = apps;
    return apps;
  }

  /// Fetches a single app's launcher icon as PNG bytes, rendering it natively
  /// only when a tile actually needs it. Results are cached per package so
  /// scrolling a grid back and forth does not re-encode the same icon.
  static Future<Uint8List?> getAppIcon(String packageName) async {
    if (_iconCache.containsKey(packageName)) return _iconCache[packageName];
    final icon = await _channel.invokeMethod<Uint8List>('getAppIcon', packageName);
    _iconCache[packageName] = icon;
    return icon;
  }

  /// Persists the managed list for the freeze receiver, which runs without the
  /// UI and reads it straight from native preferences.
  static Future<void> setFreezePackages(List<String> packageNames) async {
    await _channel.invokeMethod<void>('setFreezePackages', packageNames);
  }

  static Future<bool> disableApps(List<String> packageNames) async {
    return await _channel.invokeMethod<bool>('disableApps', packageNames) ?? false;
  }

  static Future<bool> enableApps(List<String> packageNames) async {
    return await _channel.invokeMethod<bool>('enableApps', packageNames) ?? false;
  }

  /// Enables every package in [packages] (a single app, or a whole launch
  /// group) and, if [launchPackage] has a launcher UI, starts it directly
  /// as root in the same native call — one `su` session instead of two.
  static Future<bool> enableAndLaunch(List<String> packages, String? launchPackage) async {
    final result = await _channel.invokeMethod<bool>('enableAndLaunch', {
      'packages': packages,
      'launchPackage': launchPackage,
    });
    return result ?? false;
  }
}
