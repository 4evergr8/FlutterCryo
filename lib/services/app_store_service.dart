import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_group.dart';

/// Persists the managed (disable-list) package names and the launch groups
/// the user has created.
class AppStoreService {
  static const _managedKey = 'managed_packages';
  static const _groupsKey = 'app_groups';
  static const _groupCounterKey = 'group_counter';

  static Future<List<String>> loadManagedPackages() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_managedKey) ?? [];
  }

  static Future<void> saveManagedPackages(List<String> packages) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_managedKey, packages);
  }

  static Future<List<AppGroup>> loadGroups() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_groupsKey) ?? [];
    return raw.map((e) => AppGroup.fromJson(jsonDecode(e) as Map<String, dynamic>)).toList();
  }

  static Future<void> saveGroups(List<AppGroup> groups) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_groupsKey, groups.map((g) => jsonEncode(g.toJson())).toList());
  }

  /// Returns the next sequential number to use for an auto-generated group
  /// name (启动组1, 启动组2, ...). Always increments, never reused.
  static Future<int> nextGroupNumber() async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getInt(_groupCounterKey) ?? 0;
    final next = current + 1;
    await prefs.setInt(_groupCounterKey, next);
    return next;
  }
}
