/// A launch group: a set of managed apps that get enabled together when the
/// user launches any app belonging to the group. Names are assigned
/// automatically (启动组1, 启动组2, ...) — the user cannot rename a group.
class AppGroup {
  final String id;
  final String name;
  final List<String> packageNames;

  AppGroup({
    required this.id,
    required this.name,
    required this.packageNames,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'packageNames': packageNames,
      };

  factory AppGroup.fromJson(Map<String, dynamic> json) {
    return AppGroup(
      id: json['id'] as String,
      name: json['name'] as String,
      packageNames: List<String>.from(json['packageNames'] as List),
    );
  }
}
