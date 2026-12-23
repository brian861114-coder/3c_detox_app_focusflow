import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/schedule.dart';
import '../services/app_clock.dart';

class ScheduleProvider with ChangeNotifier {
  List<FocusSchedule> _schedules = [];

  bool _isLoaded = false;

  List<FocusSchedule> get schedules => List.unmodifiable(_schedules);
  bool get isLoaded => _isLoaded;

  ScheduleProvider() {
    _loadSchedules();
  }

  /// Reads everything again, after a backup was restored.
  Future<void> reload() => _loadSchedules();

  Future<void> _loadSchedules() async {
    final prefs = await SharedPreferences.getInstance();
    final String? schedulesJson = prefs.getString('focus_schedules');
    if (schedulesJson != null) {
      try {
        final List<dynamic> decoded = jsonDecode(schedulesJson);
        _schedules = decoded.map((item) => FocusSchedule.fromJson(item)).toList();
      } catch (e) {
        debugPrint('Ignoring unreadable schedules: $e');
      }
    }
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _saveSchedules() async {
    final prefs = await SharedPreferences.getInstance();
    final String encoded = jsonEncode(_schedules.map((s) => s.toJson()).toList());
    await prefs.setString('focus_schedules', encoded);
  }

  void addSchedule(FocusSchedule schedule) {
    _schedules.add(schedule);
    _saveSchedules();
    notifyListeners();
  }

  /// Replaces the schedule with the same id.
  void updateSchedule(FocusSchedule schedule) => _update((s) => s.id == schedule.id, (_) => schedule);

  void removeSchedule(String id) {
    _schedules.removeWhere((schedule) => schedule.id == id);
    _saveSchedules();
    notifyListeners();
  }

  void _update(bool Function(FocusSchedule) test, FocusSchedule Function(FocusSchedule) update) {
    if (!_schedules.any(test)) return;
    _schedules = [for (final s in _schedules) test(s) ? update(s) : s];
    _saveSchedules();
    notifyListeners();
  }

  /// Enabling also acknowledges a changed block list, clearing its warning.
  void setEnabled(String id, bool enabled) {
    _update(
      (s) => s.id == id,
      (s) => s.copyWith(isEnabled: enabled, blockListChanged: enabled ? false : s.blockListChanged),
    );
  }

  /// Ends the running window of schedule [id] early; later windows still apply.
  void skipCurrentWindow(String id) {
    final now = AppClock.now();
    _update((s) => s.id == id && s.windowEnd(now) != null, (s) => s.copyWith(skipUntil: s.windowEnd(now)));
  }

  List<FocusSchedule> schedulesUsing(String blockListId) =>
      _schedules.where((s) => s.blockListId == blockListId).toList();

  /// Turns off every schedule using a list that is being deleted, and marks
  /// them so the user notices.
  void onBlockListDeleted(String blockListId) {
    _update(
      (s) => s.blockListId == blockListId,
      (s) => s.copyWith(isEnabled: false, blockListChanged: true),
    );
  }

  /// Enabled schedules whose window contains [now].
  List<FocusSchedule> runningAt(DateTime now) =>
      _schedules.where((s) => s.isEnabled && s.windowEnd(now) != null).toList();

  /// The first enabled schedule whose window contains [now] (default: current time),
  /// together with when that window ends, or null.
  ActiveScheduleWindow? activeWindow([DateTime? now]) {
    now ??= AppClock.now();
    final running = runningAt(now);
    return running.isEmpty ? null : ActiveScheduleWindow(running.first, running.first.windowEnd(now)!);
  }
}

class ActiveScheduleWindow {
  final FocusSchedule schedule;
  final DateTime end;

  const ActiveScheduleWindow(this.schedule, this.end);
}
