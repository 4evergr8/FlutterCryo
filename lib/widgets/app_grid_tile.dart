import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/app_info.dart';
import '../services/root_app_service.dart';

/// A single app icon tile used in both the managed grid and the add-app picker.
/// Shows the icon, the app name, a grayscale disabled state, and (when
/// [selected] is true) a selection checkmark. The icon is requested from the
/// native side on first build, so only tiles that are actually laid out pay
/// the render cost.
class AppGridTile extends StatefulWidget {
  final AppInfo app;
  final bool selected;
  final VoidCallback? onTap;

  const AppGridTile({
    super.key,
    required this.app,
    this.selected = false,
    this.onTap,
  });

  @override
  State<AppGridTile> createState() => _AppGridTileState();
}

class _AppGridTileState extends State<AppGridTile> {
  static const double _iconSize = 46;

  static const ColorFilter _grayscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  Uint8List? _icon;

  @override
  void initState() {
    super.initState();
    _loadIcon();
  }

  @override
  void didUpdateWidget(covariant AppGridTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Filtering the grid reuses this State for a different app at the same
    // index, so the previously loaded icon has to be dropped and refetched.
    if (oldWidget.app.packageName != widget.app.packageName) {
      _icon = null;
      _loadIcon();
    }
  }

  Future<void> _loadIcon() async {
    final packageName = widget.app.packageName;
    final icon = await RootAppService.getAppIcon(packageName);
    if (!mounted || widget.app.packageName != packageName) return;
    setState(() => _icon = icon);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final app = widget.app;

    Widget iconChild = _icon != null
        ? Image.memory(
            _icon!,
            width: _iconSize,
            height: _iconSize,
            gaplessPlayback: true,
          )
        : Container(
            width: _iconSize,
            height: _iconSize,
            color: colorScheme.surfaceContainerHighest,
            child: Icon(Icons.apps, color: colorScheme.onSurfaceVariant, size: 20),
          );

    if (app.isDisabled) {
      iconChild = ColorFiltered(colorFilter: _grayscale, child: iconChild);
    }

    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: iconChild,
                ),
                if (widget.selected)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.check_circle, color: colorScheme.primary, size: 18),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              app.appName,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: app.isDisabled
                        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.55)
                        : colorScheme.onSurface,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
