import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/language_provider.dart';
import '../services/native_bridge.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'panel.dart';

const _seenKey = 'has_seen_permissions';

Future<bool> hasSeenPermissions() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_seenKey) ?? false;
}

/// First-launch dialog with the [PermissionPanel].
Future<void> showPermissionDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      final t = context.watch<LanguageProvider>().translate;
      return AlertDialog(
        title: Text(t('perm_title')),
        insetPadding: const EdgeInsets.all(16),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(t('perm_desc')), const SizedBox(height: 16), const PermissionPanel()],
            ),
          ),
        ),
        actions: [
          AppButton(
            label: t('done'),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(_seenKey, true);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      );
    },
  );
}

/// Rebuilds with the granted permissions, checked again whenever the user comes
/// back from system settings. Null until known, empty off Android.
class PermissionStatusBuilder extends StatefulWidget {
  final Widget Function(BuildContext, Map<String, bool>? status) builder;
  const PermissionStatusBuilder({super.key, required this.builder});

  @override
  State<PermissionStatusBuilder> createState() => _PermissionStatusBuilderState();
}

class _PermissionStatusBuilderState extends State<PermissionStatusBuilder> {
  late final AppLifecycleListener _lifecycle;
  Map<String, bool>? _status;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  Future<void> _check() async {
    final status = await NativeBridge.getPermissionStatus();
    if (mounted) setState(() => _status = status);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _status);
}

/// Each permission blocking depends on, its state, and a link to its settings page.
class PermissionPanel extends StatelessWidget {
  static const _items = [
    ('accessibility', AppIcons.accessibility, NativeBridge.requestAccessibilityPermission),
    ('overlay', AppIcons.overlay, NativeBridge.requestOverlayPermission),
    ('usage', AppIcons.usage, NativeBridge.requestUsageStatsPermission),
    ('battery', AppIcons.battery, NativeBridge.requestBatteryOptimizationPermission),
  ];

  const PermissionPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return PermissionStatusBuilder(
      builder: (context, status) => Panel(
        children: [
          for (final (key, icon, request) in _items)
            PanelRow(
              icon: icon,
              label: t('perm_$key'),
              detail: t('perm_${key}_detail'),
              onTap: request,
              trailing: switch (status?[key]) {
                null => const Icon(AppIcons.next, size: 18, color: AppColors.hint),
                true => Text(t('perm_granted'), style: AppText.detail.copyWith(color: AppColors.greenText)),
                false => Text(t('perm_missing'), style: AppText.detail.copyWith(color: AppColors.redText)),
              },
            ),
          if (status?['accessibility'] != true)
            PanelRow(
              icon: AppIcons.help,
              label: t('perm_restricted'),
              detail: t('perm_restricted_detail'),
              onTap: NativeBridge.openAppInfo,
              trailing: const Icon(AppIcons.next, size: 18, color: AppColors.hint),
            ),
        ],
      ),
    );
  }
}
