import '../models/block_list.dart';
import '../models/focus_session.dart';
import '../models/lock_mode.dart';
import '../models/schedule.dart';

/// Everything the Android blocker needs to decide on its own, without this app
/// running. Parsed by BlockRules.kt; keep the two in step.
///
/// Depends only on stored state, never on the current time, so an unchanged
/// result means nothing has to be sent.
Map<String, Object?> buildBlockRules({
  required FocusSession? session,
  required List<FocusSchedule> schedules,
  required List<BlockList> blockLists,
  required BlockList? Function(String? id) resolve,
  required Set<String> allowedApps,
  required bool guard,
  required bool isWaiting,
  required String blockedMessage,
  required String Function(String key) translate,
}) {
  String scheduleName(FocusSchedule schedule) => [
    '${schedule.startLabel} – ${schedule.endLabel}',
    schedule.isWholePhone ? translate('scope_phone') : resolve(schedule.blockListId)?.name ?? '',
  ].join(' · ');

  return {
    'guard': guard,
    // Keeps the trusted clock in charge although nothing may be locked.
    'waiting': isWaiting,
    'session': session == null
        ? null
        : {
            'scheduleId': session.scheduleId,
            'name': session.allowedApps == null ? resolve(session.blockListId)?.name ?? '' : translate('scope_phone'),
            'locked': session.lock != LockMode.none,
            'apps': session.blockedApps,
            'sites': session.blockedSites,
            // Present only when the whole phone is locked.
            'allowed': ?session.allowedApps,
            'periods': [
              for (final (start, end) in session.focusPeriods())
                [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
            ],
          },
    'schedules': [
      for (final schedule in schedules)
        if (schedule.isEnabled)
          {
            'id': schedule.id,
            'name': scheduleName(schedule),
            'locked': schedule.lock != LockMode.none,
            'weekdays': schedule.weekdays,
            'startMinute': schedule.startHour * 60 + schedule.startMinute,
            'durationMinutes': schedule.durationMinutes,
            'skipUntil': schedule.skipUntil?.millisecondsSinceEpoch ?? 0,
            'apps': resolve(schedule.blockListId)?.apps ?? const <String>[],
            'sites': resolve(schedule.blockListId)?.effectiveSites ?? const <String>[],
            if (schedule.isWholePhone) 'allowed': allowedApps.toList(),
          },
    ],
    'always': [
      for (final list in blockLists)
        if (list.isAlwaysOn)
          {
            'id': list.id,
            'name': list.name,
            'locked': list.lock != LockMode.none,
            'dailyMinutes': list.dailyMinutes,
            'dailyOpens': list.dailyOpens,
            'apps': list.apps,
            'sites': list.effectiveSites,
          },
    ],
    'strings': {
      for (final key in const [
        'blocked_title',
        'blocked_until',
        'blocked_always',
        'blocked_allowance',
        'leave',
        'new_tab',
        'remind_title',
        'health_title',
        'health_text',
      ])
        key: translate(key),
      'blocked_message': blockedMessage,
    },
  };
}
