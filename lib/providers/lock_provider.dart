import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/app_clock.dart';

/// Settings of the unlock challenges, and the waiting periods already started.
class LockProvider with ChangeNotifier {
  static const delayChoices = [5, 10, 30, 60];
  static const textLengthChoices = [30, 60, 120, 240];

  /// After a wait ends, unlocking stays possible for this long. Without a limit
  /// one wait started in advance would unlock at any later moment.
  static const unlockWindow = Duration(minutes: 10);

  /// How long a forgotten password takes to be replaced.
  static const passwordResetWait = Duration(hours: 24);

  /// How long it then stays possible, for the same reason as [unlockWindow].
  static const passwordResetWindow = Duration(hours: 24);
  static const _passwordResetKey = 'lockPasswordResetAt';

  int _delayMinutes = 10;
  int _textLength = 60;
  String? _passwordHash;
  bool _isGuardOn = false;
  int? _passwordResetAt;
  String _blockedMessage = '';

  /// When each started wait ends, by the id of what is locked.
  Map<String, int> _readyAt = {};
  bool _isLoaded = false;

  LockProvider() {
    _load();
  }

  bool get isLoaded => _isLoaded;
  int get delayMinutes => _delayMinutes;
  int get textLength => _textLength;
  bool get hasPassword => _passwordHash != null;

  /// The user's own words for the blocked page.
  String get blockedMessage => _blockedMessage;

  /// Whether system pages that could disable this app are closed while locked.
  bool get isGuardOn => _isGuardOn;

  /// Reads everything again, after a backup was restored.
  Future<void> reload() => _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _delayMinutes = prefs.getInt('lockDelayMinutes') ?? 10;
    _textLength = prefs.getInt('lockTextLength') ?? 60;
    _passwordHash = prefs.getString('lockPasswordHash');
    _isGuardOn = prefs.getBool('lockGuard') ?? false;
    _blockedMessage = prefs.getString('blockedMessage') ?? '';
    _passwordResetAt = prefs.getInt(_passwordResetKey);
    _readyAt = Map<String, int>.from(json.decode(prefs.getString('lockReadyAt') ?? '{}'));
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _update(Future<void> Function(SharedPreferences) save) async {
    notifyListeners();
    await save(await SharedPreferences.getInstance());
  }

  Future<void> setDelayMinutes(int value) {
    _delayMinutes = value;
    return _update((prefs) => prefs.setInt('lockDelayMinutes', value));
  }

  Future<void> setTextLength(int value) {
    _textLength = value;
    return _update((prefs) => prefs.setInt('lockTextLength', value));
  }

  Future<void> setGuard(bool value) {
    _isGuardOn = value;
    return _update((prefs) => prefs.setBool('lockGuard', value));
  }

  Future<void> setBlockedMessage(String value) {
    _blockedMessage = value.trim();
    return _update((prefs) => prefs.setString('blockedMessage', _blockedMessage));
  }

  // --- Password ---

  static String _hash(String password, String salt) => '$salt:${sha256.convert(utf8.encode('$salt$password'))}';

  Future<void> setPassword(String password) {
    final random = Random.secure();
    final salt = base64Url.encode(List.generate(16, (_) => random.nextInt(256)));
    final hash = _passwordHash = _hash(password, salt);
    _passwordResetAt = null;
    return _update((prefs) async {
      await prefs.setString('lockPasswordHash', hash);
      await prefs.remove(_passwordResetKey);
    });
  }

  /// When a forgotten password can be replaced, or null when that was not asked for.
  DateTime? get passwordResetAt {
    final millis = _passwordResetAt;
    if (millis == null) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(millis);
    return AppClock.now().isAfter(at.add(passwordResetWindow)) ? null : at;
  }

  Future<void> startPasswordReset() {
    final at = _passwordResetAt = AppClock.now().add(passwordResetWait).millisecondsSinceEpoch;
    return _update((prefs) => prefs.setInt(_passwordResetKey, at));
  }

  /// The password turned out to be known after all.
  Future<void> cancelPasswordReset() async {
    if (_passwordResetAt == null) return;
    _passwordResetAt = null;
    await _update((prefs) => prefs.remove(_passwordResetKey));
  }

  bool checkPassword(String password) {
    final stored = _passwordHash;
    return stored != null && _hash(password, stored.split(':').first) == stored;
  }

  // --- Random text ---

  /// Leaves out characters that are easy to confuse.
  String randomText() {
    const characters = 'abcdefghjkmnpqrstuvwxyz23456789';
    final random = Random.secure();
    return List.generate(_textLength, (_) => characters[random.nextInt(characters.length)]).join();
  }

  // --- Waiting ---

  /// When the wait for [id] ends, or null when none is running or it expired.
  DateTime? readyAt(String id) {
    final ms = _readyAt[id];
    if (ms == null) return null;
    final ready = DateTime.fromMillisecondsSinceEpoch(ms);
    return AppClock.now().isAfter(ready.add(unlockWindow)) ? null : ready;
  }

  Future<void> startWaiting(String id) {
    _readyAt[id] = AppClock.now().add(Duration(minutes: _delayMinutes)).millisecondsSinceEpoch;
    return _saveWaits();
  }

  Future<void> clearWait(String id) {
    _readyAt.remove(id);
    return _saveWaits();
  }

  Future<void> _saveWaits() => _update((prefs) => prefs.setString('lockReadyAt', json.encode(_readyAt)));
}
