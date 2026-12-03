import 'package:flutter/material.dart';

import '../models/app_group.dart';
import '../models/app_info.dart';
import '../services/app_store_service.dart';
import '../services/root_app_service.dart';
import '../utils/app_name_sort.dart';
import '../widgets/app_grid_tile.dart';
import 'add_app_screen.dart';
import 'create_group_screen.dart';

/// Main screen: shows the apps the user has added to the managed list,
/// grouped into launch groups where applicable. Tapping an app enables it
/// (and, for a grouped app, every app in its group) then launches it if it
/// has a UI. Long-press opens per-app actions (disable, group membership,
/// remove). The bottom button disables every managed app at once.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<AppInfo> _managedApps = [];
  List<AppGroup> _groups = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload(fresh: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Apps may have been frozen while the page was in the background. Re-read
    // the native enable/disable state each time the page becomes visible so
    // the icons reflect what is actually enabled.
    // Re-arming here rather than only during initState keeps the foreground
    // service start legal: the platform rejects it unless the app is resumed.
    if (state == AppLifecycleState.resumed && !_loading) {
      _syncFreezePackages();
      _reload();
    }
  }

  Future<void> _syncFreezePackages() =>
      RootAppService.setFreezePackages(_managedApps.map((a) => a.packageName).toList());

  Future<void> _reload({bool fresh = true}) async {
    final managedPackages = await AppStoreService.loadManagedPackages();
    final groups = await AppStoreService.loadGroups();
    final allApps = await RootAppService.getInstalledApps(useCache: !fresh);
    final byPackage = {for (final app in allApps) app.packageName: app};

    final managed = <AppInfo>[];
    for (final pkg in managedPackages) {
      final app = byPackage[pkg];
      if (app != null) managed.add(app);
    }

    // A group can reference a package that is no longer installed; those
    // entries are dropped here so the grid never looks up a missing app, and
    // a group left with nothing is removed entirely.
    final available = managed.map((a) => a.packageName).toSet();
    for (final group in groups) {
      group.packageNames.removeWhere((pkg) => !available.contains(pkg));
    }
    groups.removeWhere((group) => group.packageNames.isEmpty);

    setState(() {
      _managedApps = managed;
      _groups = groups;
      _loading = false;
    });

    await _syncFreezePackages();
  }

  Future<void> _persistManagedList() async {
    await AppStoreService.saveManagedPackages(_managedApps.map((a) => a.packageName).toList());
  }

  Future<void> _persistGroups() async {
    await AppStoreService.saveGroups(_groups);
  }

  AppGroup? _groupForPackage(String packageName) {
    for (final group in _groups) {
      if (group.packageNames.contains(packageName)) return group;
    }
    return null;
  }

  Future<void> _openAddScreen() async {
    final selected = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => AddAppScreen(
          managed: _managedApps.map((a) => a.packageName).toSet(),
        ),
      ),
    );
    if (selected == null) return;

    final allApps = await RootAppService.getInstalledApps();
    final byPackage = {for (final app in allApps) app.packageName: app};
    final chosen = selected.toSet();

    setState(() {
      _managedApps = [
        for (final pkg in selected)
          if (byPackage[pkg] != null) byPackage[pkg]!,
      ];
      // Apps dropped from the managed list also leave their group; a group
      // left with nothing disappears.
      for (final group in _groups) {
        group.packageNames.removeWhere((pkg) => !chosen.contains(pkg));
      }
      _groups.removeWhere((group) => group.packageNames.isEmpty);
    });
    await _persistManagedList();
    await _persistGroups();
    await _syncFreezePackages();
  }

  Future<void> _openCreateGroupScreen() async {
    final ungrouped = _managedApps.where((a) => _groupForPackage(a.packageName) == null).toList()
      ..sort(compareByAppName);
    final selected = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => CreateGroupScreen(apps: ungrouped)),
    );
    if (selected == null || selected.isEmpty) return;

    final number = await AppStoreService.nextGroupNumber();
    final group = AppGroup(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: '启动组$number',
      packageNames: selected,
    );
    setState(() => _groups.add(group));
    await _persistGroups();
  }

  Future<void> _openEditGroupScreen(AppGroup group) async {
    final editable = <AppInfo>[
      ..._managedApps.where((a) => _groupForPackage(a.packageName) == null),
      ...group.packageNames.map((pkg) => _managedApps.firstWhere((a) => a.packageName == pkg)),
    ]..sort(compareByAppName);

    final selected = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => CreateGroupScreen(
          apps: editable,
          initialSelection: group.packageNames.toSet(),
          title: '编辑启动组',
          confirmLabel: '保存',
        ),
      ),
    );
    if (selected == null) return;

    setState(() {
      if (selected.isEmpty) {
        _groups.removeWhere((g) => g.id == group.id);
      } else {
        group.packageNames
          ..clear()
          ..addAll(selected);
      }
    });
    await _persistGroups();
  }

  Future<void> _disableAll() async {
    final toDisable = _managedApps.where((a) => !a.isDisabled).map((a) => a.packageName).toList();
    if (toDisable.isEmpty) return;
    setState(() => _busy = true);
    await RootAppService.disableApps(toDisable);
    setState(() {
      for (final app in _managedApps) {
        if (toDisable.contains(app.packageName)) app.isDisabled = true;
      }
      _busy = false;
    });
  }

  Future<void> _onTapApp(AppInfo app) async {
    setState(() => _busy = true);
    final group = _groupForPackage(app.packageName);
    final toEnable = group != null ? group.packageNames : [app.packageName];
    await RootAppService.enableAndLaunch(toEnable, app.hasLauncher ? app.packageName : null);
    setState(() {
      for (final pkg in toEnable) {
        final target = _managedApps.firstWhere((a) => a.packageName == pkg);
        target.isDisabled = false;
      }
      _busy = false;
    });
  }

  Widget _buildAppGrid(List<AppInfo> apps) {
    apps.sort(compareByAppName);
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5),
      itemCount: apps.length,
      itemBuilder: (context, index) {
        final app = apps[index];
        return AppGridTile(
          app: app,
          onTap: () => _onTapApp(app),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: ColoredBox(color: Colors.white));

    final colorScheme = Theme.of(context).colorScheme;
    final ungroupedApps = _managedApps.where((a) => _groupForPackage(a.packageName) == null).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cryo 停用管理'),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_add),
            tooltip: '新增启动组',
            onPressed: _openCreateGroupScreen,
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '添加应用',
            onPressed: _openAddScreen,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _managedApps.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.apps, size: 48, color: colorScheme.outline),
                        const SizedBox(height: 12),
                        const Text('列表为空，点击右上角添加应用'),
                      ],
                    ),
                  )
                : ListView(
                    children: [
                      for (final group in _groups)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      group.name,
                                      style: Theme.of(context).textTheme.titleSmall,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined),
                                    tooltip: '编辑该组',
                                    onPressed: () => _openEditGroupScreen(group),
                                  ),
                                ],
                              ),
                            ),
                            _buildAppGrid(
                              group.packageNames
                                  .map((pkg) => _managedApps.firstWhere((a) => a.packageName == pkg))
                                  .toList(),
                            ),
                          ],
                        ),
                      if (ungroupedApps.isNotEmpty) ...[
                        if (_groups.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                            child: Text('未分组', style: Theme.of(context).textTheme.titleSmall),
                          ),
                        _buildAppGrid(ungroupedApps),
                      ],
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: (_busy || _managedApps.isEmpty) ? null : _disableAll,
                  icon: const Icon(Icons.pause_circle_outline),
                  label: const Text('一键停用'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
