class AppInfo {
  final String packageName;
  final String appName;
  final bool isSystemApp;
  final bool hasLauncher;
  bool isDisabled;

  AppInfo({
    required this.packageName,
    required this.appName,
    required this.isSystemApp,
    required this.hasLauncher,
    required this.isDisabled,
  });

  factory AppInfo.fromMap(Map<dynamic, dynamic> map) {
    return AppInfo(
      packageName: map['packageName'] as String,
      appName: map['appName'] as String,
      isSystemApp: map['isSystemApp'] as bool,
      hasLauncher: map['hasLauncher'] as bool,
      isDisabled: map['isDisabled'] as bool,
    );
  }
}
