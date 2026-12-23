import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/schedule.dart';
import '../providers/block_list_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/schedule_provider.dart';
import '../services/app_clock.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/page_body.dart';
import '../widgets/panel.dart';
import '../widgets/schedule_form.dart';
import '../widgets/unlock.dart';

class SchedulePage extends StatelessWidget {
  const SchedulePage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final schedules = context.watch<ScheduleProvider>().schedules;

    return PageBody(
      title: t('schedules'),
      footer: AppButton(
        label: t('add_schedule'),
        icon: AppIcons.add,
        large: true,
        onPressed: () => showScheduleForm(context),
      ),
      children: [
        if (schedules.isEmpty) EmptyMessage(t('no_schedules')),
        for (final schedule in schedules)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: _ScheduleCard(schedule)),
      ],
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  final FocusSchedule schedule;
  const _ScheduleCard(this.schedule);

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final schedules = context.read<ScheduleProvider>();
    final blockList = context.watch<BlockListProvider>().find(schedule.blockListId);
    final isListMissing = schedule.blockListId != null && blockList == null;
    final needsAttention = schedule.blockListChanged || isListMissing;
    final days = [...schedule.weekdays]..sort();

    return Panel(
      isWarning: needsAttention,
      children: [
        InkWell(
          onTap: () => _edit(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('${schedule.startLabel} – ${schedule.endLabel}', style: AppText.time),
                      ),
                    ),
                    CupertinoSwitch(
                      activeTrackColor: AppColors.green,
                      value: schedule.isEnabled,
                      onChanged: (enabled) => enabled
                          ? schedules.setEnabled(schedule.id, true)
                          : _withdraw(context, () => schedules.setEnabled(schedule.id, false)),
                    ),
                    IconButton(
                      icon: const Icon(AppIcons.delete, color: AppColors.red),
                      tooltip: t('delete'),
                      onPressed: () => _withdraw(context, () => schedules.removeSchedule(schedule.id)),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          days.map((day) => t('day_$day')).join(' '),
                          formatDuration(schedule.durationMinutes, t),
                          if (!schedule.isEnabled) t('schedule_disabled'),
                        ].join(' · '),
                        style: AppText.detail,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.blueText,
                        textStyle: Theme.of(context).textTheme.bodyMedium,
                      ),
                      onPressed: () => _edit(context),
                      child: Text(t('edit')),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (schedule.isWholePhone) _iconText(AppIcons.wholePhone, t('scope_phone')),
                _iconText(AppIcons.block, blockList?.name ?? t('default_list')),
                _iconText(lockIcon(schedule.lock), t('lock_${schedule.lock.name}')),
                if (needsAttention) _iconText(AppIcons.warning, t('blocklist_changed_hint'), color: AppColors.redText),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<bool> _unlock(BuildContext context) async =>
      !schedule.isEnabled ||
      schedule.windowEnd(AppClock.now()) == null ||
      await requestUnlock(context, schedule.lock, id: schedule.id);

  Future<void> _edit(BuildContext context) async {
    if (await _unlock(context) && context.mounted) showScheduleForm(context, existing: schedule);
  }

  /// Disables or removes the schedule through [change]. Free outside its window;
  /// inside it the lock applies, and the session it started ends too.
  Future<void> _withdraw(BuildContext context, VoidCallback change) async {
    final focus = context.read<FocusProvider>();
    if (!await _unlock(context)) return;
    // Before stopping the session, or the schedule would start it again.
    change();
    if (focus.session?.scheduleId == schedule.id) focus.stopFocus();
  }

  Widget _iconText(IconData icon, String text, {Color color = AppColors.ink}) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          IconTile(icon, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppText.detail.copyWith(color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
