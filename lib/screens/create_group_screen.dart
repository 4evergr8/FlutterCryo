import 'package:flutter/material.dart';

import '../models/app_info.dart';
import '../utils/app_name_sort.dart';
import '../widgets/app_grid_tile.dart';

/// Lets the user pick which managed apps belong to a launch group. Used both
/// for creating a new group and for editing an existing one: in edit mode
/// [initialSelection] holds the group's current members, and saving an empty
/// selection means the group is deleted. The group's name is assigned
/// automatically by the caller — the user cannot choose one here.
class CreateGroupScreen extends StatefulWidget {
  final List<AppInfo> apps;
  final Set<String> initialSelection;
  final String title;
  final String confirmLabel;

  const CreateGroupScreen({
    super.key,
    required this.apps,
    this.initialSelection = const {},
    this.title = '新增启动组',
    this.confirmLabel = '创建',
  });

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  late final Set<String> _selected = {...widget.initialSelection};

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
    // While editing, an empty selection is a valid outcome: it deletes the
    // group, so the confirm action must stay enabled.
    final canConfirm = _selected.isNotEmpty || widget.initialSelection.isNotEmpty;

    // Selected apps float to the top of the picker, everything else keeps the
    // usual name ordering.
    final apps = [...widget.apps]..sort((a, b) {
        final aSelected = _selected.contains(a.packageName);
        final bSelected = _selected.contains(b.packageName);
        if (aSelected != bSelected) return aSelected ? -1 : 1;
        return compareByAppName(a, b);
      });

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: canConfirm ? () => Navigator.of(context).pop(_selected.toList()) : null,
            child: Text('${widget.confirmLabel}${_selected.isEmpty ? '' : ' (${_selected.length})'}'),
          ),
        ],
      ),
      body: apps.isEmpty
          ? const Center(child: Text('没有可分组的应用，请先在主页添加应用'))
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5),
              itemCount: apps.length,
              itemBuilder: (context, index) {
                final app = apps[index];
                return AppGridTile(
                  app: app,
                  selected: _selected.contains(app.packageName),
                  onTap: () => _toggleSelected(app.packageName),
                );
              },
            ),
    );
  }
}
