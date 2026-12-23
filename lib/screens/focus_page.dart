import 'package:flutter/cupertino.dart' show CupertinoPageRoute, CupertinoTimerPickerMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/lock_mode.dart';
import '../providers/block_list_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/lock_provider.dart';
import '../providers/schedule_provider.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/music_panel.dart';
import '../widgets/page_body.dart';
import '../widgets/panel.dart';
import '../widgets/start_focus.dart';
import '../widgets/permission_dialog.dart';
import '../widgets/timer_dial.dart';
import '../widgets/unlock.dart';
import '../widgets/wheel_sheet.dart';
import 'allowed_apps_screen.dart';
import 'block_lists_page.dart';
import 'settings_screen.dart';

class FocusPage extends StatelessWidget {
  const FocusPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: context.watch<LanguageProvider>().translate('nav_focus'),
      actions: const [_SettingsButton()],
      children: const [
        _ProtectionNotice(),
        _TimerCard(),
        SizedBox(height: 20),
        _SessionSettings(),
        SizedBox(height: 16),
        MusicPanel(),
      ],
    );
  }
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: AppColors.blueText, textStyle: Theme.of(context).textTheme.bodyMedium),
      icon: const Icon(AppIcons.settings, size: 24),
      label: Text(context.watch<LanguageProvider>().translate('settings')),
      onPressed: () => Navigator.push(context, CupertinoPageRoute<void>(builder: (_) => const SettingsScreen())),
    );
  }
}

/// Shown only while accessibility access, which website blocking needs, is off.
class _ProtectionNotice extends StatelessWidget {
  const _ProtectionNotice();

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return PermissionStatusBuilder(
      builder: (context, status) => status?['accessibility'] != false
          ? const SizedBox()
          : Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Panel(
                isWarning: true,
                children: [
                  PanelRow(
                    icon: AppIcons.warning,
                    label: t('protection_off'),
                    detail: t('protection_off_detail'),
                    trailing: const Icon(AppIcons.next, size: 18, color: AppColors.hint),
                    onTap: () => showPermissionDialog(context),
                  ),
                ],
              ),
            ),
    );
  }
}

class _TimerCard extends StatelessWidget {
  const _TimerCard();

  @override
  Widget build(BuildContext context) {
    return const Panel(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, 22, 16, 16),
          child: Column(children: [_Countdown(), SizedBox(height: 22), _SessionButton()]),
        ),
      ],
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown();

  @override
  Widget build(BuildContext context) {
    final focus = context.watch<FocusProvider>();
    final t = context.watch<LanguageProvider>().translate;
    final caption = focus.isResting
        ? 'resting'
        : focus.isSessionActive
            ? 'focus_active'
            : 'ready_to_focus';
    return TimerDial(
      seconds: focus.remainingSeconds,
      fraction: focus.remainingFraction,
      caption: t(caption),
      colors: focus.isResting
          ? const [Color(0xFFFF9500), Color(0xFFFFCC00)]
          : focus.isSessionActive
              ? const [Color(0xFF34C759), Color(0xFF7BE07B)]
              : const [Color(0xFF007AFF), Color(0xFF5AC8FA)],
      editLabel: t('edit_time'),
      onTap: focus.isSessionActive ? null : () => _pickDuration(context),
    );
  }
}

Future<void> _pickDuration(BuildContext context) async {
  final focus = context.read<FocusProvider>();
  final picked = await pickDuration(
    context,
    title: context.read<LanguageProvider>().translate('set_focus_time'),
    initial: Duration(seconds: focus.focusSeconds),
    mode: CupertinoTimerPickerMode.hms,
  );
  if (picked != null && picked > Duration.zero) focus.setFocusDuration(picked);
}

class _SessionButton extends StatelessWidget {
  const _SessionButton();

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final (isActive, lock) = context.select((FocusProvider p) => (p.isSessionActive, p.activeLock));

    if (!isActive) {
      return AppButton(label: t('start_focus'), icon: AppIcons.play, large: true, onPressed: () => startFocus(context));
    }
    final isStrict = lock == LockMode.strict;
    return AppButton(
      label: isStrict ? t('lock_strict') : t('give_up'),
      icon: lock == LockMode.none ? AppIcons.stop : lockIcon(lock),
      tone: isStrict ? ButtonTone.plain : ButtonTone.danger,
      large: true,
      onPressed: () => _giveUp(context, lock),
    );
  }

  Future<void> _giveUp(BuildContext context, LockMode lock) async {
    final focus = context.read<FocusProvider>();
    final schedules = context.read<ScheduleProvider>();
    final session = focus.session;
    if (!await requestUnlock(context, lock, id: 'session')) return;
    // The session may have ended, or another begun, while the challenge was open.
    if (session == null || focus.session != session) return;
    // Also ends the schedule's window, or it would start again at once.
    if (session.scheduleId case final id?) schedules.skipCurrentWindow(id);
    focus.stopFocus();
  }
}

/// Block list, Pomodoro and lock are fixed once a session starts, so only
/// the alarm stays visible then.
class _SessionSettings extends StatelessWidget {
  const _SessionSettings();

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final focus = context.watch<FocusProvider>();
    final blockLists = context.watch<BlockListProvider>();
    final locks = context.watch<LockProvider>();
    final activeList = blockLists.find(blockLists.activeId);

    return Panel(
      children: [
        if (!focus.isSessionActive) ...[
          PanelRow(
            icon: focus.isWholePhone ? AppIcons.wholePhone : AppIcons.block,
            label: t('scope'),
            detail: t(focus.isWholePhone ? 'scope_phone' : 'scope_list'),
            trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
            onTap: () => pickScope(context, isWholePhone: focus.isWholePhone, onPicked: focus.setWholePhone),
          ),
          if (focus.isWholePhone)
            PanelRow(
              icon: AppIcons.allowed,
              label: t('allowed_apps'),
              detail: t('allowed_count', arguments: {'count': '${blockLists.allowedApps.length}'}),
              trailing: const Icon(AppIcons.next, size: 18, color: AppColors.hint),
              onTap: () => Navigator.push(context, CupertinoPageRoute<void>(builder: (_) => const AllowedAppsScreen())),
            ),
          PanelRow(
            icon: AppIcons.block,
            label: activeList?.name ?? '',
            detail: activeList == null ? null : blockListSummary(activeList, t),
            trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
            onTap: () => _pickBlockList(context),
          ),
          SwitchRow(
            icon: AppIcons.focus,
            label: t('pomodoro_mode'),
            value: focus.isPomodoroMode,
            onToggle: focus.togglePomodoroMode,
          ),
          PanelRow(
            icon: lockIcon(focus.lockMode),
            label: t('lock_mode'),
            detail: lockDetail(focus.lockMode, locks, t) ?? t('lock_${focus.lockMode.name}'),
            trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
            onTap: () => pickLockMode(context, current: focus.lockMode, onPicked: focus.setLockMode),
          ),
        ],
        SwitchRow(
          icon: AppIcons.alarm,
          label: t('enable_alarm'),
          value: focus.isAlarmEnabled,
          onToggle: focus.toggleAlarm,
        ),
      ],
    );
  }

  void _pickBlockList(BuildContext context) {
    final blockLists = context.read<BlockListProvider>();
    showRowSheet(
      context,
      (sheet) => [
        for (final list in blockLists.lists)
          PanelRow(
            label: list.name,
            trailing: list.id == blockLists.activeId ? const Icon(AppIcons.check, color: AppColors.blue) : null,
            onTap: () async {
              Navigator.pop(sheet);
              if (await requestUnlock(context, defaultListLock(context), id: 'default')) blockLists.setActive(list.id);
            },
          ),
      ],
    );
  }
}
