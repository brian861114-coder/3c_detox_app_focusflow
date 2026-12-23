import 'lock_mode.dart';

class FocusSchedule {
  final String id;
  final List<int> weekdays; // 1 = Monday, 7 = Sunday
  final int startHour; // 0-23
  final int startMinute; // 0-59
  final int durationMinutes;
  final String? blockListId; // optional: which block list to use
  final bool isEnabled; // whether this schedule is active
  final bool blockListChanged; // flag: associated block list was modified/deleted

  /// What it takes to end a running window early.
  final LockMode lock;

  /// Locks the whole phone instead of only the block list.
  final bool isWholePhone;

  /// Whether its session takes Pomodoro rests, in which nothing is blocked.
  final bool isPomodoro;

  /// Set after an early unlock: the schedule stays off until then.
  final DateTime? skipUntil;

  FocusSchedule({
    required this.id,
    required this.weekdays,
    required this.startHour,
    required this.startMinute,
    required this.durationMinutes,
    this.blockListId,
    this.isEnabled = true,
    this.blockListChanged = false,
    this.lock = LockMode.strict,
    this.isWholePhone = false,
    this.isPomodoro = false,
    this.skipUntil,
  });

  String get startLabel => _clock(startHour * 60 + startMinute);

  /// Wall-clock end; wraps past midnight.
  String get endLabel => _clock(startHour * 60 + startMinute + durationMinutes);

  static String _clock(int minutes) {
    final hour = (minutes ~/ 60 % 24).toString().padLeft(2, '0');
    final minute = (minutes % 60).toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// When the window containing [now] ends, or null outside any window.
  /// Ignores [isEnabled].
  DateTime? windowEnd(DateTime now) {
    if (skipUntil case final skip? when now.isBefore(skip)) return null;
    // Today's occurrence, then yesterday's in case it crosses midnight.
    for (final offset in const [0, 1]) {
      final day = DateTime(now.year, now.month, now.day - offset);
      if (!weekdays.contains(day.weekday)) continue;
      final start = DateTime(day.year, day.month, day.day, startHour, startMinute);
      final end = start.add(Duration(minutes: durationMinutes));
      if (!now.isBefore(start) && now.isBefore(end)) return end;
    }
    return null;
  }

  FocusSchedule copyWith({
    String? id,
    List<int>? weekdays,
    int? startHour,
    int? startMinute,
    int? durationMinutes,
    String? blockListId,
    bool? isEnabled,
    bool? blockListChanged,
    LockMode? lock,
    DateTime? skipUntil,
  }) {
    return FocusSchedule(
      id: id ?? this.id,
      weekdays: weekdays ?? this.weekdays,
      startHour: startHour ?? this.startHour,
      startMinute: startMinute ?? this.startMinute,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      blockListId: blockListId ?? this.blockListId,
      isEnabled: isEnabled ?? this.isEnabled,
      blockListChanged: blockListChanged ?? this.blockListChanged,
      lock: lock ?? this.lock,
      isWholePhone: isWholePhone,
      isPomodoro: isPomodoro,
      skipUntil: skipUntil ?? this.skipUntil,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'weekdays': weekdays,
        'startHour': startHour,
        'startMinute': startMinute,
        'durationMinutes': durationMinutes,
        'blockListId': blockListId,
        'isEnabled': isEnabled,
        'blockListChanged': blockListChanged,
        'lock': lock.name,
        'isWholePhone': isWholePhone,
        'isPomodoro': isPomodoro,
        'skipUntil': skipUntil?.millisecondsSinceEpoch,
      };

  factory FocusSchedule.fromJson(Map<String, dynamic> json) {
    return FocusSchedule(
      id: json['id'],
      weekdays: List<int>.from(json['weekdays']),
      startHour: json['startHour'],
      startMinute: json['startMinute'],
      durationMinutes: json['durationMinutes'],
      blockListId: json['blockListId'],
      isEnabled: json['isEnabled'] ?? true,
      blockListChanged: json['blockListChanged'] ?? false,
      // Schedules were always strict before 2.0.
      lock: LockMode.parse(json['lock'], fallback: LockMode.strict),
      isWholePhone: json['isWholePhone'] ?? false,
      isPomodoro: json['isPomodoro'] ?? false,
      skipUntil: json['skipUntil'] == null ? null : DateTime.fromMillisecondsSinceEpoch(json['skipUntil']),
    );
  }
}
