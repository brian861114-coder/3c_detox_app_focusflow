import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/lock_mode.dart';
import '../models/schedule.dart';
import '../providers/block_list_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/schedule_provider.dart';
import '../services/app_clock.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'panel.dart';
import 'unlock.dart';
import 'wheel_sheet.dart';

String formatDuration(int minutes, String Function(String) t) => [
  if (minutes >= 60) '${minutes ~/ 60} ${t('hours_unit')}',
  if (minutes % 60 != 0) '${minutes % 60} ${t('minutes_unit')}',
].join(' ');

/// Adds a schedule, or edits [existing].
Future<void> showScheduleForm(BuildContext context, {FocusSchedule? existing}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _ScheduleForm(existing: existing),
);

class _ScheduleForm extends StatefulWidget {
  final FocusSchedule? existing;
  const _ScheduleForm({this.existing});

  @override
  State<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends State<_ScheduleForm> {
  late final _existing = widget.existing;
  late final Set<int> _days = {...?_existing?.weekdays};
  late TimeOfDay _start = TimeOfDay(hour: _existing?.startHour ?? 8, minute: _existing?.startMinute ?? 0);
  late int _duration = _existing?.durationMinutes ?? 60;

  /// Whether the schedule's window was already open, and so unlocked, on opening.
  late final bool _wasRunning = _isRunning;

  /// Null follows whichever list is active when the schedule starts.
  late String? _blockListId = context.read<BlockListProvider>().find(_existing?.blockListId)?.id;

  late LockMode _lock = _existing?.lock ?? LockMode.strict;
  late bool _isWholePhone = _existing?.isWholePhone ?? false;

  late bool _isPomodoro = _existing?.isPomodoro ?? false;

  bool get _isRunning {
    final existing = _existing;
    return existing != null && existing.isEnabled && existing.windowEnd(AppClock.now()) != null;
  }

  @override
  void initState() {
    super.initState();
    _wasRunning;
  }

  String _t(String key) => context.read<LanguageProvider>().translate(key);

  Future<void> _pickStart() async {
    final time = await pickTime(context, title: _t('start_time'), initial: _start);
    if (time != null) setState(() => _start = time);
  }

  Future<void> _pickDuration() async {
    final duration = await pickDuration(
      context,
      title: _t('duration'),
      initial: Duration(minutes: _duration),
    );
    if (duration != null) setState(() => _duration = duration.inMinutes);
  }

  void _pickBlockList() {
    final lists = context.read<BlockListProvider>().lists;
    showRowSheet(
      context,
      (sheet) => [
        for (final (id, name) in [(null, _t('default_list')), for (final list in lists) (list.id, list.name)])
          PanelRow(
            label: name,
            trailing: id == _blockListId ? const Icon(AppIcons.check, color: AppColors.blue) : null,
            onTap: () {
              Navigator.pop(sheet);
              setState(() => _blockListId = id);
            },
          ),
      ],
    );
  }

  Future<void> _submit() async {
    final existing = _existing;
    // It may have started while the form was open.
    if (existing != null && _isRunning && !_wasRunning) {
      if (!await requestUnlock(context, existing.lock, id: existing.id) || !mounted) return;
    }
    final schedules = context.read<ScheduleProvider>();
    final focus = context.read<FocusProvider>();
    final schedule = FocusSchedule(
      id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      weekdays: _days.toList()..sort(),
      startHour: _start.hour,
      startMinute: _start.minute,
      durationMinutes: _duration,
      blockListId: _blockListId,
      lock: _lock,
      isWholePhone: _isWholePhone,
      isPomodoro: _isPomodoro,
      isEnabled: existing?.isEnabled ?? true,
      // Already unlocked for now: editing must not lock it again.
      skipUntil: existing?.skipUntil,
    );
    if (existing == null) {
      schedules.addSchedule(schedule);
    } else {
      schedules.updateSchedule(schedule);
      // Still inside the window it starts again at once, with the new settings.
      if (focus.session?.scheduleId == schedule.id) focus.stopFocus();
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final list = context.watch<BlockListProvider>().find(_blockListId);
    const chevron = Icon(AppIcons.choose, size: 18, color: AppColors.hint);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(_existing == null ? 'add_schedule' : 'edit_schedule'),
              textAlign: TextAlign.center,
              style: AppText.section,
            ),
            const SizedBox(height: 16),
            Panel(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      for (var day = 1; day <= 7; day++) ...[
                        if (day > 1) const SizedBox(width: 5),
                        Expanded(child: _dayToggle(day, t('day_$day'))),
                      ],
                    ],
                  ),
                ),
                PanelRow(
                  icon: AppIcons.clock,
                  label: t('start_time'),
                  trailing: _value(_start.format24()),
                  onTap: _pickStart,
                ),
                PanelRow(
                  icon: AppIcons.hourglass,
                  label: t('duration'),
                  trailing: _value(_duration == 0 ? '0 ${t('minutes_unit')}' : formatDuration(_duration, t)),
                  onTap: _pickDuration,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Panel(
              children: [
                PanelRow(
                  icon: _isWholePhone ? AppIcons.wholePhone : AppIcons.block,
                  label: t('scope'),
                  detail: t(_isWholePhone ? 'scope_phone' : 'scope_list'),
                  trailing: chevron,
                  onTap: () => pickScope(
                    context,
                    isWholePhone: _isWholePhone,
                    onPicked: (value) => setState(() => _isWholePhone = value),
                  ),
                ),
                PanelRow(
                  icon: AppIcons.block,
                  label: t('block_list'),
                  detail: list?.name ?? t('default_list'),
                  trailing: chevron,
                  onTap: _pickBlockList,
                ),
                PanelRow(
                  icon: lockIcon(_lock),
                  label: t('lock_mode'),
                  detail: t('lock_${_lock.name}'),
                  trailing: chevron,
                  onTap: () => pickLockMode(context, current: _lock, onPicked: (mode) => setState(() => _lock = mode)),
                ),
                SwitchRow(
                  icon: AppIcons.focus,
                  label: t('pomodoro_mode'),
                  detail: t('schedule_pomodoro_detail'),
                  value: _isPomodoro,
                  onToggle: () => setState(() => _isPomodoro = !_isPomodoro),
                ),
              ],
            ),
            const SizedBox(height: 24),
            AppButton(
              label: t(_existing == null ? 'add_schedule' : 'save'),
              large: true,
              onPressed: _days.isEmpty || _duration == 0 ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

  /// A tappable value, as in iOS date rows.
  Widget _value(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: AppText.detail.copyWith(fontSize: 18, color: AppColors.blueText)),
  );

  Widget _dayToggle(int day, String label) {
    final isSelected = _days.contains(day);
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? AppColors.blue : AppColors.paper,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => isSelected ? _days.remove(day) : _days.add(day)),
          child: SizedBox(
            height: 44,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                style: AppText.detail.copyWith(
                  color: isSelected ? AppColors.surface : AppColors.ink,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
