import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/block_list.dart';
import '../models/focus_session.dart';
import '../models/lock_mode.dart';
import '../services/alarm.dart';
import '../services/app_clock.dart';
import '../services/native_bridge.dart';
import 'block_list_provider.dart';
import 'music_provider.dart';

// Keys of the pre-FocusSession timer state, removed on load.
const _legacyTimerKeys = [
  'isFocusing',
  'isResting',
  'endTime',
  'pomodoroElapsedSeconds',
  'savedFocusSeconds',
  'remainingSecondsAtSave',
];

/// Runs focus sessions and owns their settings.
class FocusProvider with ChangeNotifier {
  static const _defaultFocusSeconds = 30 * 60;
  static const _sessionKey = 'focusSession';

  final BlockListProvider _blockLists;
  final MusicProvider _music;
  late final Alarm _alarm = Alarm(onChanged: notifyListeners);

  int _focusSeconds = _defaultFocusSeconds;
  bool _isPomodoroMode = true;
  LockMode _lockMode = LockMode.none;
  bool _isAlarmEnabled = false;
  bool _isWholePhone = false;

  FocusSession? _session;
  Timer? _ticker;
  bool _isLoaded = false;

  /// Completes once settings and any stored session are available.
  late final Future<void> ready;

  FocusProvider({required BlockListProvider blockLists, required MusicProvider music})
      : _blockLists = blockLists,
        _music = music {
    _blockLists.addListener(_growSession);
    ready = _load();
  }

  bool get isLoaded => _isLoaded;

  bool get isSessionActive => _session != null;
  bool get isResting => _session?.isResting ?? false;

  FocusSession? get session => _session;

  /// What it takes to give up right now.
  LockMode get activeLock => _session?.activeLock ?? LockMode.none;

  int get focusSeconds => _focusSeconds;
  bool get isPomodoroMode => _isPomodoroMode;

  /// The lock used by manually started sessions.
  LockMode get lockMode => _lockMode;

  /// Whether manually started sessions lock the whole phone.
  bool get isWholePhone => _isWholePhone;
  bool get isAlarmEnabled => _isAlarmEnabled;
  bool get isAlarmRinging => _alarm.isRinging;

  int get remainingSeconds => _session?.remainingSeconds(AppClock.now()) ?? _focusSeconds;

  /// Share of the current countdown that is left, 1.0 when idle.
  double get remainingFraction {
    final session = _session;
    if (session == null) return 1;
    final total = session.isResting ? FocusSession.pomodoroRest.inSeconds : session.plannedFocusSeconds;
    return total <= 0 ? 0 : (remainingSeconds / total).clamp(0.0, 1.0);
  }

  // --- Storage ---

  /// Reads everything again, after a backup was restored.
  Future<void> reload() => _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([_blockLists.ready, _music.ready]);

    _isPomodoroMode = prefs.getBool('isPomodoroMode') ?? true;
    // Before 2.0 there was only a strict-mode switch.
    _lockMode = LockMode.parse(
      prefs.getString('lockMode'),
      fallback: prefs.getBool('isStrictMode') == true ? LockMode.strict : LockMode.none,
    );
    _isAlarmEnabled = prefs.getBool('isAlarmEnabled') ?? false;
    _isWholePhone = prefs.getBool('isWholePhone') ?? false;
    _focusSeconds = prefs.getInt('userFocusDurationSeconds') ?? _defaultFocusSeconds;

    for (final key in _legacyTimerKeys) {
      await prefs.remove(key);
    }
    await _restoreSession(prefs);

    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _restoreSession(SharedPreferences prefs) async {
    final stored = prefs.getString(_sessionKey);
    if (stored == null) return;
    try {
      final session = FocusSession.fromJson(stored);
      if (session.advance(AppClock.now()).contains(SessionEvent.completed)) {
        // It finished while the app was closed: do not ring.
        await prefs.remove(_sessionKey);
      } else {
        _run(session, playMusic: false);
      }
    } catch (e) {
      debugPrint('Discarding unreadable focus session: $e');
      await prefs.remove(_sessionKey);
    }
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isPomodoroMode', _isPomodoroMode);
    await prefs.setString('lockMode', _lockMode.name);
    await prefs.setBool('isAlarmEnabled', _isAlarmEnabled);
    await prefs.setBool('isWholePhone', _isWholePhone);
    await prefs.setInt('userFocusDurationSeconds', _focusSeconds);
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    final session = _session;
    if (session == null) {
      await prefs.remove(_sessionKey);
    } else {
      await prefs.setString(_sessionKey, session.toJson());
    }
  }

  // --- Settings ---

  void _updateSettings(VoidCallback change) {
    change();
    _saveSettings();
    notifyListeners();
  }

  void setFocusDuration(Duration duration) {
    if (isSessionActive) return;
    _updateSettings(() => _focusSeconds = duration.inSeconds);
  }

  void togglePomodoroMode() {
    if (isSessionActive) return;
    _updateSettings(() => _isPomodoroMode = !_isPomodoroMode);
  }

  void setLockMode(LockMode mode) {
    if (isSessionActive) return;
    _updateSettings(() => _lockMode = mode);
  }

  void setWholePhone(bool value) {
    if (isSessionActive) return;
    _updateSettings(() => _isWholePhone = value);
  }

  void toggleAlarm() => _updateSettings(() => _isAlarmEnabled = !_isAlarmEnabled);

  void stopAlarm() => _alarm.stop();

  // --- Session ---

  void startFocus({bool? isWholePhone}) {
    _begin(
      focusSeconds: _focusSeconds,
      lock: _lockMode,
      pomodoro: _isPomodoroMode,
      playMusic: true,
      isWholePhone: isWholePhone ?? _isWholePhone,
      blockList: _blockLists.resolve(null),
    );
  }

  /// Runs a schedule's window as a session, set up the way the schedule says.
  /// Silent, as it may start in the middle of the night.
  void startScheduledFocus({
    required int durationSeconds,
    required String scheduleId,
    required LockMode lock,
    required bool isWholePhone,
    required bool pomodoro,
    String? blockListId,
  }) {
    _begin(
      focusSeconds: durationSeconds,
      lock: lock,
      scheduleId: scheduleId,
      pomodoro: pomodoro,
      playMusic: false,
      isWholePhone: isWholePhone,
      blockList: _blockLists.resolve(blockListId),
    );
  }

  void _begin({
    required int focusSeconds,
    required LockMode lock,
    String? scheduleId,
    required bool pomodoro,
    required bool playMusic,
    required bool isWholePhone,
    required BlockList? blockList,
  }) {
    _alarm.stop();
    _run(
      FocusSession.start(
        now: AppClock.now(),
        focusSeconds: focusSeconds,
        pomodoro: pomodoro,
        lock: lock,
        scheduleId: scheduleId,
        blockListId: blockList?.id,
        blockedApps: blockList?.apps ?? const [],
        blockedSites: blockList?.effectiveSites ?? const [],
        allowedApps: isWholePhone ? _blockLists.allowedApps.toList() : null,
      ),
      playMusic: playMusic,
    );
    notifyListeners();
  }

  void _run(FocusSession session, {required bool playMusic}) {
    _session = session;
    _blockLists.isLocked = true;
    _syncNativeService();
    _saveSession();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _music.onSessionStarted(play: playMusic);
  }

  /// Additions to the list apply to the running session at once; removals wait
  /// for the next one.
  void _growSession() {
    final session = _session;
    final list = _blockLists.find(session?.blockListId);
    if (session == null || list == null || !session.include(list.apps, list.effectiveSites)) return;
    _syncNativeService();
    _saveSession();
    notifyListeners();
  }

  void _tick() {
    final session = _session;
    if (session == null) return;
    final events = session.advance(AppClock.now());
    if (events.contains(SessionEvent.completed)) {
      stopFocus();
      if (_isAlarmEnabled) _alarm.ring();
      return;
    }
    if (events.isNotEmpty) {
      _syncNativeService();
      _saveSession();
    }
    notifyListeners();
  }

  void stopFocus() {
    _ticker?.cancel();
    _session = null;
    _blockLists.isLocked = false;
    _syncNativeService();
    _saveSession();
    _music.onSessionEnded();
    notifyListeners();
  }

  /// Tells the native blocker what the current phase needs:
  /// block the session's apps while focusing, block nothing while resting.
  void _syncNativeService() {
    final session = _session;
    if (session == null) {
      NativeBridge.stopPersistentService();
      return;
    }
    NativeBridge.startPersistentService(
      session.isFocusing ? session.blockedApps : const [],
      session.remainingSeconds(AppClock.now()),
      resting: session.isResting,
    );
  }

  @override
  void dispose() {
    _blockLists.removeListener(_growSession);
    _ticker?.cancel();
    _alarm.dispose();
    super.dispose();
  }
}
