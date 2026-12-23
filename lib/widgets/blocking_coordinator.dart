import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../providers/block_list_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/lock_provider.dart';
import '../providers/schedule_provider.dart';
import '../services/app_clock.dart';
import '../services/block_rules.dart';
import '../services/native_bridge.dart';

/// Keeps the native blocker's rules up to date, and turns an open schedule
/// window into a visible focus session.
class BlockingCoordinator extends StatefulWidget {
  final Widget child;
  const BlockingCoordinator({super.key, required this.child});

  @override
  State<BlockingCoordinator> createState() => _BlockingCoordinatorState();
}

class _BlockingCoordinatorState extends State<BlockingCoordinator> {
  late final Timer _timer;
  late final _focus = context.read<FocusProvider>();
  late final _schedules = context.read<ScheduleProvider>();
  late final _blockLists = context.read<BlockListProvider>();
  late final _locks = context.read<LockProvider>();
  late final _language = context.read<LanguageProvider>();
  late final _sources = Listenable.merge([_focus, _schedules, _blockLists, _locks, _language]);
  late final AppLifecycleListener _lifecycle;
  String? _sentRules;

  /// Wait for stored state, so nothing restored is overwritten. FocusProvider
  /// loads after the block lists.
  bool get _isLoaded => _focus.isLoaded && _schedules.isLoaded && _locks.isLoaded;

  @override
  void initState() {
    super.initState();
    _sources.addListener(_onChanged);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _onTime());
    _lifecycle = AppLifecycleListener(onResume: _onTime);
    _onTime();
  }

  Future<void> _onTime() async {
    await AppClock.sync();
    if (mounted) _startDueSchedule();
  }

  /// Starts a due schedule first, so there is no gap without a session in which
  /// its settings could be changed.
  void _onChanged() {
    if (!_isLoaded) return;
    _startDueSchedule();
    _syncRules();
  }

  void _syncRules() {
    final rules = json.encode(buildBlockRules(
      session: _focus.session,
      schedules: _schedules.schedules,
      blockLists: _blockLists.lists,
      resolve: _blockLists.resolve,
      allowedApps: _blockLists.allowedApps,
      guard: _locks.isGuardOn,
      isWaiting: _locks.passwordResetAt != null,
      blockedMessage: _locks.blockedMessage,
      translate: _language.translate,
    ));
    if (rules == _sentRules) return;
    _sentRules = rules;
    NativeBridge.syncRules(rules);
  }

  void _startDueSchedule() {
    if (!_isLoaded || _focus.isSessionActive || AppClock.isTampered.value) return;
    final window = _schedules.activeWindow();
    if (window == null) return;
    final remainingSeconds = window.end.difference(AppClock.now()).inSeconds;
    if (remainingSeconds <= 0) return;
    _focus.startScheduledFocus(
      durationSeconds: remainingSeconds,
      scheduleId: window.schedule.id,
      lock: window.schedule.lock,
      isWholePhone: window.schedule.isWholePhone,
      pomodoro: window.schedule.isPomodoro,
      blockListId: window.schedule.blockListId,
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    _sources.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
