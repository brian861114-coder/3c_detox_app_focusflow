import 'dart:convert';
import 'lock_mode.dart';

enum FocusPhase { focusing, resting }

enum SessionEvent { enteredRest, resumedFocus, completed }

/// A running focus session, driven by wall-clock timestamps so it survives
/// timer drift, backgrounding and process restarts.
class FocusSession {
  static const pomodoroFocus = Duration(minutes: 25);
  static const pomodoroRest = Duration(minutes: 5);

  FocusPhase phase;

  /// When the current countdown (focus or rest) reaches zero.
  DateTime phaseEnd;

  /// Focusing in Pomodoro mode: when the next rest starts.
  DateTime? pomodoroBlockEnd;

  /// Resting: focus time left to resume after the rest.
  Duration savedFocus;

  final bool pomodoro;
  final LockMode lock;

  /// The schedule that started this session, if any.
  final String? scheduleId;
  /// The list being blocked, so that additions to it can be taken over.
  final String? blockListId;
  final List<String> blockedApps;
  final List<String> blockedSites;

  /// Set when the whole phone is locked: the only apps that stay usable.
  final List<String>? allowedApps;

  /// Set for scheduled sessions: rests are taken out of the focus time, so the
  /// session ends exactly here instead of running late.
  final DateTime? deadline;

  /// Planned focus length, for showing progress.
  final int plannedFocusSeconds;

  FocusSession({
    required this.phase,
    required this.phaseEnd,
    this.pomodoroBlockEnd,
    this.savedFocus = Duration.zero,
    required this.pomodoro,
    required this.lock,
    this.scheduleId,
    this.deadline,
    this.blockListId,
    required this.blockedApps,
    this.blockedSites = const [],
    this.allowedApps,
    required this.plannedFocusSeconds,
  });

  factory FocusSession.start({
    required DateTime now,
    required int focusSeconds,
    required bool pomodoro,
    required LockMode lock,
    String? scheduleId,
    String? blockListId,
    required List<String> blockedApps,
    List<String> blockedSites = const [],
    List<String>? allowedApps,
  }) {
    return FocusSession(
      phase: FocusPhase.focusing,
      phaseEnd: now.add(Duration(seconds: focusSeconds)),
      pomodoroBlockEnd: pomodoro ? now.add(pomodoroFocus) : null,
      pomodoro: pomodoro,
      lock: lock,
      scheduleId: scheduleId,
      deadline: scheduleId == null ? null : now.add(Duration(seconds: focusSeconds)),
      blockListId: blockListId,
      blockedApps: List.of(blockedApps),
      blockedSites: List.of(blockedSites),
      allowedApps: allowedApps,
      plannedFocusSeconds: focusSeconds,
    );
  }

  bool get isFocusing => phase == FocusPhase.focusing;
  bool get isResting => phase == FocusPhase.resting;

  /// What it takes to end the session now. A rest can be left freely, except in
  /// a scheduled session, whose window would still be running.
  LockMode get activeLock => isFocusing || scheduleId != null ? lock : LockMode.none;

  /// Also blocks [apps] and [sites]. Returns whether any of them were new.
  bool include(Iterable<String> apps, Iterable<String> sites) {
    final newApps = apps.where((app) => !blockedApps.contains(app)).toList();
    final newSites = sites.where((site) => !blockedSites.contains(site)).toList();
    blockedApps.addAll(newApps);
    blockedSites.addAll(newSites);
    return newApps.isNotEmpty || newSites.isNotEmpty;
  }

  int remainingSeconds(DateTime now) {
    final ms = phaseEnd.difference(now).inMilliseconds;
    return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
  }

  /// Whether a rest starts at [blockEnd]: not when the session is over by then,
  /// or when the rest would run past the deadline.
  bool _restsAt(DateTime blockEnd) {
    final deadline = this.deadline;
    return blockEnd.isBefore(phaseEnd) && (deadline == null || blockEnd.add(pomodoroRest).isBefore(deadline));
  }

  /// Applies every phase transition due at [now], in order, using the
  /// scheduled transition times (not [now]) so catch-up after a restart is exact.
  /// After [SessionEvent.completed] the session must be discarded.
  List<SessionEvent> advance(DateTime now) {
    final events = <SessionEvent>[];
    while (true) {
      if (isFocusing) {
        final blockEnd = pomodoroBlockEnd;
        if (blockEnd != null && !now.isBefore(blockEnd) && _restsAt(blockEnd)) {
          savedFocus = phaseEnd.difference(blockEnd);
          phase = FocusPhase.resting;
          phaseEnd = blockEnd.add(pomodoroRest);
          pomodoroBlockEnd = null;
          events.add(SessionEvent.enteredRest);
          continue;
        }
        if (!now.isBefore(phaseEnd)) {
          events.add(SessionEvent.completed);
        }
        return events;
      }
      if (now.isBefore(phaseEnd)) return events;
      final restEnd = phaseEnd;
      phase = FocusPhase.focusing;
      phaseEnd = deadline ?? restEnd.add(savedFocus);
      pomodoroBlockEnd = restEnd.add(pomodoroFocus);
      savedFocus = Duration.zero;
      events.add(SessionEvent.resumedFocus);
    }
  }

  /// Every focus period still to come as (start, end), so the native blocker can
  /// follow the whole session on its own. The running period starts at the epoch.
  List<(DateTime, DateTime)> focusPeriods() {
    final copy = FocusSession.fromJson(toJson());
    final periods = <(DateTime, DateTime)>[];
    var start = DateTime.fromMillisecondsSinceEpoch(0);
    while (true) {
      if (copy.isResting) {
        start = copy.phaseEnd;
        copy.advance(start);
      }
      final blockEnd = copy.pomodoroBlockEnd;
      final end = blockEnd != null && copy._restsAt(blockEnd) ? blockEnd : copy.phaseEnd;
      periods.add((start, end));
      if (copy.advance(end).contains(SessionEvent.completed)) return periods;
    }
  }

  String toJson() => json.encode({
        'phase': phase.name,
        'phaseEnd': phaseEnd.millisecondsSinceEpoch,
        'pomodoroBlockEnd': pomodoroBlockEnd?.millisecondsSinceEpoch,
        'savedFocusMs': savedFocus.inMilliseconds,
        'pomodoro': pomodoro,
        'lock': lock.name,
        'scheduleId': scheduleId,
        'deadline': deadline?.millisecondsSinceEpoch,
        'blockListId': blockListId,
        'blockedApps': blockedApps,
        'blockedSites': blockedSites,
        'allowedApps': allowedApps,
        'plannedFocusSeconds': plannedFocusSeconds,
      });

  factory FocusSession.fromJson(String source) {
    final map = json.decode(source) as Map<String, dynamic>;
    final blockEnd = map['pomodoroBlockEnd'] as int?;
    return FocusSession(
      phase: FocusPhase.values.byName(map['phase'] as String),
      phaseEnd: DateTime.fromMillisecondsSinceEpoch(map['phaseEnd'] as int),
      pomodoroBlockEnd: blockEnd == null ? null : DateTime.fromMillisecondsSinceEpoch(blockEnd),
      savedFocus: Duration(milliseconds: map['savedFocusMs'] as int? ?? 0),
      pomodoro: map['pomodoro'] as bool? ?? false,
      // Sessions saved before 2.0 only knew strict or not.
      lock: LockMode.parse(map['lock'], fallback: map['strict'] == true ? LockMode.strict : LockMode.none),
      scheduleId: map['scheduleId'] as String?,
      deadline: map['deadline'] == null ? null : DateTime.fromMillisecondsSinceEpoch(map['deadline'] as int),
      blockListId: map['blockListId'] as String?,
      blockedApps: List<String>.from(map['blockedApps'] as List? ?? const []),
      blockedSites: List<String>.from(map['blockedSites'] as List? ?? const []),
      allowedApps: map['allowedApps'] == null ? null : List<String>.from(map['allowedApps'] as List),
      plannedFocusSeconds: map['plannedFocusSeconds'] as int? ?? 0,
    );
  }
}
