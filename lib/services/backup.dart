import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/block_list.dart';
import '../models/lock_mode.dart';
import '../models/schedule.dart';

const _app = 'focus_on';

/// What a backup holds. Left out: the password (it would be readable in the
/// file), music (its files stay on the phone) and anything about a running session.
const _keys = {
  'language_code': String,
  'blockLists': List,
  'activeBlockListId': String,
  'allowedApps': List,
  'focus_schedules': String,
  'isPomodoroMode': bool,
  'lockMode': String,
  'isAlarmEnabled': bool,
  'isWholePhone': bool,
  'userFocusDurationSeconds': int,
  'lockDelayMinutes': int,
  'lockTextLength': int,
  'lockGuard': bool,
  'blockedMessage': String,
};

Future<String> createBackup() async {
  final prefs = await SharedPreferences.getInstance();
  return const JsonEncoder.withIndent('  ').convert({
    'app': _app,
    'version': 1,
    'settings': {
      for (final key in _keys.keys)
        if (prefs.containsKey(key)) key: prefs.get(key),
    },
  });
}

/// Reads and checks a backup without changing anything.
/// Throws [FormatException] when it is not a usable one.
Map<String, Object> readBackup(String source) {
  try {
    final data = json.decode(source) as Map<String, dynamic>;
    if (data['app'] != _app || data['version'] != 1) throw const FormatException('Not a focus_on backup');
    final settings = <String, Object>{};
    for (final MapEntry(:key, :value) in (data['settings'] as Map<String, dynamic>).entries) {
      final isValid = switch (_keys[key]) {
        const (String) => value is String,
        const (bool) => value is bool,
        const (int) => value is int && value > 0,
        const (List) => value is List && value.every((item) => item is String),
        // Written by a newer version.
        _ => null,
      };
      if (isValid == null) continue;
      if (!isValid) throw FormatException('Unexpected value for $key');
      settings[key] = value is List ? List<String>.from(value) : value as Object;
    }
    // Both must be readable, or the app would silently start without them.
    final lists = (settings['blockLists'] as List<String>).map(BlockList.fromJson).toList();
    if (lists.isEmpty || lists.any((list) => list.id.isEmpty)) throw const FormatException('No block lists');
    for (final item in json.decode(settings['focus_schedules'] as String? ?? '[]') as List) {
      FocusSchedule.fromJson(item as Map<String, dynamic>);
    }
    return settings;
  } on FormatException {
    rethrow;
  } on TypeError catch (e) {
    throw FormatException('Unexpected structure: $e');
  }
}

/// Stores checked [settings]. The providers have to be reloaded afterwards.
Future<void> restoreBackup(Map<String, Object> settings) async {
  final prefs = await SharedPreferences.getInstance();
  for (final MapEntry(:key, :value) in settings.entries) {
    await switch (value) {
      final String text => prefs.setString(key, text),
      final bool flag => prefs.setBool(key, flag),
      final int number => prefs.setInt(key, number),
      _ => prefs.setStringList(key, value as List<String>),
    };
  }
}

/// Whether [settings] lock something with a password, which a backup never contains.
bool needsPassword(Map<String, Object> settings) {
  final password = LockMode.password.name;
  return settings['lockMode'] == password ||
      (settings['blockLists'] as List<String>).any((list) => BlockList.fromJson(list).lock == LockMode.password) ||
      (json.decode(settings['focus_schedules'] as String? ?? '[]') as List).any((item) => item['lock'] == password);
}
