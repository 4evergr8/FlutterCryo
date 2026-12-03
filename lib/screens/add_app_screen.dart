import 'package:flutter/material.dart';

import '../models/app_filter.dart';
import '../models/app_info.dart';
import '../services/root_app_service.dart';
import '../utils/app_name_sort.dart';
import '../widgets/app_grid_tile.dart';

/// Lets the user search/filter every installed app and edit the managed
/// (freezable) list: apps already on the list start out selected, and
/// deselecting one removes it. Returns the full new package list via
/// [Navigator.pop] when the user confirms.
class AddAppScreen extends StatefulWidget {
  final Set<String> managed;

  const AddAppScreen({super.key, required this.managed});

  @override
  State<AddAppScreen> createState() => _AddAppScreenState();
}

class _AddAppScreenState extends State<AddAppScreen> {
  List<AppInfo> _allApps = [];
  bool _loading = true;
  String _query = '';
  AppFilter _filter = AppFilter.all;
  late final Set<String> _selected = {...widget.managed};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final apps = await RootAppService.getInstalledApps();
    apps.sort(compareByAppName);
    setState(() {
      _allApps = apps;
      _loading = false;
    });
  }

  List<AppInfo> get _visibleApps {
    return _allApps.where((app) {
      if (_filter == AppFilter.user && app.isSystemApp) return false;
      if (_filter == AppFilter.system && !app.isSystemApp) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return app.appName.toLowerCase().contains(q) || app.packageName.toLowerCase().contains(q);
    }).toList();
  }

  void _toggleSelected(String packageName) {
    setState(() {
      if (_selected.contains(packageName)) {
        _selected.remove(packageName);
      } else {
        _selected.add(packageName);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleApps;

    return Scaffold(
      appBar: AppBar(
        title: const Text('添加应用'),
        actions: [
          TextButton(
            onPressed: (_selected.isEmpty && widget.managed.isEmpty)
                ? null
                : () => Navigator.of(context).pop(_selected.toList()),
            child: Text('保存${_selected.isEmpty ? '' : ' (${_selected.length})'}'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: '搜索应用名称或包名',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: AppFilter.values.map((f) {
                final selected = _filter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: selected,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? const Center(child: Text('没有找到匹配的应用'))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final app = visible[index];
                          return AppGridTile(
                            app: app,
                            selected: _selected.contains(app.packageName),
                            onTap: () => _toggleSelected(app.packageName),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
