import 'package:flutter/cupertino.dart' show CupertinoTabBar;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../services/native_bridge.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/permission_dialog.dart';
import '../widgets/start_focus.dart';
import 'block_lists_page.dart';
import 'focus_page.dart';
import 'schedule_page.dart';

/// The three main pages behind a bottom navigation bar.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!await hasSeenPermissions() && mounted) showPermissionDialog(context);
    });
    _lifecycle = AppLifecycleListener(onResume: _runLaunchAction);
    _runLaunchAction();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Does what a Quick Settings tile asked for, if one opened the app.
  Future<void> _runLaunchAction() async {
    final action = await NativeBridge.takeLaunchAction();
    if (action == null || !mounted) return;
    await context.read<FocusProvider>().ready;
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    setState(() => _index = 0);
    await startFocus(context, wholePhone: action == 'wholePhone');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final isRinging = context.select((FocusProvider p) => p.isAlarmRinging);

    return AnnotatedRegion(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: _scaffold(t, isRinging),
    );
  }

  Widget _scaffold(String Function(String) t, bool isRinging) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: _index,
              children: const [FocusPage(), SchedulePage(), BlockListsPage()],
            ),
          ),
          if (isRinging) const _AlarmBanner(),
        ],
      ),
      bottomNavigationBar: CupertinoTabBar(
        currentIndex: _index,
        onTap: (index) => setState(() => _index = index),
        height: 62,
        iconSize: 27,
        backgroundColor: AppColors.surface.withValues(alpha: 0.94),
        activeColor: AppColors.blueText,
        inactiveColor: const Color(0xFF636366),
        items: [
          for (final (icon, key) in const [
            (AppIcons.focus, 'nav_focus'),
            (AppIcons.schedule, 'schedules'),
            (AppIcons.block, 'block_lists'),
          ])
            BottomNavigationBarItem(icon: Icon(icon), label: t(key)),
        ],
      ),
    );
  }
}

class _AlarmBanner extends StatelessWidget {
  const _AlarmBanner();

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          const IconTile(AppIcons.alarm),
          const SizedBox(width: 12),
          Expanded(child: Text(t('alarm_ringing'), style: AppText.body)),
          AppButton(
            label: t('stop_alarm'),
            onPressed: context.read<FocusProvider>().stopAlarm,
          ),
        ],
      ),
    );
  }
}
