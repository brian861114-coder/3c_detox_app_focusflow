import 'package:flutter_test/flutter_test.dart';
import 'package:focus_flow/models/block_list.dart';
import 'package:focus_flow/models/block_presets.dart';
import 'package:focus_flow/models/focus_session.dart';
import 'package:focus_flow/models/installed_app.dart';
import 'package:focus_flow/models/lock_mode.dart';
import 'package:focus_flow/models/schedule.dart';
import 'package:focus_flow/models/site_rule.dart';
import 'package:focus_flow/providers/lock_provider.dart';
import 'package:focus_flow/services/backup.dart';
import 'package:focus_flow/services/block_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t0 = DateTime(2026, 12, 23, 9);
  DateTime at(int minutes) => t0.add(Duration(minutes: minutes));

  FocusSession session({required int minutes, String? scheduleId, bool pomodoro = true}) => FocusSession.start(
        now: t0,
        focusSeconds: minutes * 60,
        pomodoro: pomodoro,
        lock: LockMode.randomText,
        scheduleId: scheduleId,
        blockedApps: const ['app'],
        blockedSites: const ['x.com'],
      );

  group('normalizeSite', () {
    test('reduces input to a rule', () {
      expect(normalizeSite(' https://www.X.com/ '), 'x.com');
      expect(normalizeSite('m.gamer.com.tw/?a=1'), 'gamer.com.tw');
      expect(normalizeSite('youtube.com/shorts/'), 'youtube.com/shorts');
      expect(normalizeSite('m.com'), 'm.com');
      expect(normalizeSite('hentai'), 'hentai');
      expect(normalizeSite('巴哈姆特'), '巴哈姆特');
    });
    test('rejects rules that would match nearly everything', () {
      for (final input in ['', '  ', 'a', 'co', 'two words', 'https://']) {
        expect(normalizeSite(input), isNull, reason: input);
      }
    });
  });

  test('presets are already normalized and find their apps', () {
    for (final site in [...adultSites, for (final preset in blockPresets) ...preset.sites]) {
      expect(normalizeSite(site), site);
    }
    const apps = [
      InstalledApp(name: 'X', packageName: 'com.twitter.android'),
      InstalledApp(name: 'Mo PTT', packageName: 'mong.moptt'),
      InstalledApp(name: 'Manga Reader', packageName: 'org.manga'),
      InstalledApp(name: '巴哈姆特', packageName: 'tw.com.gamer.android.activecenter'),
    ];
    Iterable<String> found(String name) => blockPresets.firstWhere((p) => p.name == name).packagesIn(apps);
    expect(found('X'), ['com.twitter.android']);
    expect(found('PTT'), ['mong.moptt']);
    expect(found('NGA'), isEmpty);
    expect(found('巴哈姆特'), ['tw.com.gamer.android.activecenter']);
  });

  group('FocusSession.focusPeriods', () {
    test('lists every focus period of a pomodoro session', () {
      final periods = session(minutes: 60).focusPeriods();
      expect(periods.map((p) => p.$2), [at(25), at(55), at(70)]);
      expect(periods.skip(1).map((p) => p.$1), [at(30), at(60)]);
    });
    test('is the same at any moment of one period', () {
      final a = session(minutes: 60);
      final before = a.focusPeriods();
      a.advance(at(10));
      expect(a.focusPeriods(), before);
      a.advance(at(27));
      expect(a.focusPeriods().first, (at(30), at(55)));
    });
  });

  test('a scheduled session ends on time, rests included', () {
    final scheduled = session(minutes: 60, scheduleId: 's');
    expect(scheduled.focusPeriods().last.$2, at(60));
    expect(scheduled.advance(at(59)), [SessionEvent.enteredRest, SessionEvent.resumedFocus]);
    expect(scheduled.advance(at(60)), [SessionEvent.completed]);
    // No rest when it would run past the end.
    expect(session(minutes: 28, scheduleId: 's').focusPeriods(), hasLength(1));
  });

  test('data saved before 2.0 keeps its strictness', () {
    final old = session(minutes: 30).toJson().replaceAll('"lock":"randomText"', '"strict":true');
    expect(FocusSession.fromJson(old).lock, LockMode.strict);
    final schedule = FocusSchedule(id: 'a', weekdays: [1], startHour: 1, startMinute: 0, durationMinutes: 5).toJson()
      ..remove('lock');
    expect(FocusSchedule.fromJson(schedule).lock, LockMode.strict);
    final list = BlockList.fromMap({'id': '1', 'name': 'n', 'apps': ['a']});
    expect(list.apps, ['a']);
    expect(list.sites, isEmpty);
    expect(list.isAlwaysOn, isFalse);
  });

  test('buildBlockRules sends enabled schedules and always-on lists', () {
    final on = BlockList(id: 'on', name: '', sites: ['ptt.cc'], blocksAdult: true, isAlwaysOn: true, dailyMinutes: 15);
    final off = BlockList(id: 'off', name: '', apps: ['app']);
    FocusSchedule schedule(String id, bool enabled) => FocusSchedule(
        id: id, weekdays: [1], startHour: 8, startMinute: 30, durationMinutes: 5, blockListId: 'off', isEnabled: enabled, isWholePhone: true);
    final rules = buildBlockRules(
      session: null,
      schedules: [schedule('yes', true), schedule('no', false)],
      blockLists: [on, off],
      resolve: (id) => id == 'off' ? off : on,
      allowedApps: {'line'},
      guard: false,
      isWaiting: false,
      blockedMessage: 'hi',
      translate: (key) => key,
    );
    final schedules = rules['schedules'] as List;
    expect(schedules.single, containsPair('startMinute', 510));
    expect(schedules.single, containsPair('apps', ['app']));
    expect(schedules.single, containsPair('allowed', ['line']));
    expect(schedules.single, containsPair('name', '08:30 – 08:35 · scope_phone'));
    expect((rules['strings'] as Map)['blocked_message'], 'hi');
    final always = (rules['always'] as List).single as Map;
    expect(always['dailyMinutes'], 15);
    expect(always['sites'], containsAll(['ptt.cc', 'porn']));
  });

  test('LockProvider checks passwords and makes random text', () async {
    SharedPreferences.setMockInitialValues({});
    final locks = LockProvider();
    while (!locks.isLoaded) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(locks.checkPassword(''), isFalse);
    await locks.setPassword('correct');
    expect(locks.checkPassword('correct'), isTrue);
    expect(locks.checkPassword('wrong'), isFalse);
    expect((await SharedPreferences.getInstance()).getString('lockPasswordHash'), isNot(contains('correct')));
    expect(locks.randomText(), hasLength(locks.textLength));
    expect(locks.readyAt('x'), isNull);
    await locks.startWaiting('x');
    expect(locks.readyAt('x')!.isAfter(DateTime.now()), isTrue);
  });

  test('limits: any extra use counts as loosening', () {
    BlockList list(int minutes, int opens) => BlockList(id: '', name: '', dailyMinutes: minutes, dailyOpens: opens);
    bool looser(BlockList from, int minutes, int opens) => from.isLoosenedBy(minutes: minutes, opens: opens);
    expect(looser(list(0, 0), 5, 0), isTrue);
    expect(looser(list(0, 0), 0, 1), isTrue);
    expect(looser(list(10, 3), 0, 0), isFalse);
    expect(looser(list(10, 0), 10, 3), isFalse);
    expect(looser(list(10, 3), 10, 0), isTrue);
    expect(looser(list(10, 3), 0, 3), isTrue);
    expect(looser(list(10, 3), 5, 4), isTrue);
    expect(looser(list(10, 3), 5, 3), isFalse);
  });

  group('backup', () {
    final list = BlockList(id: '1', name: 'n', sites: ['x.com'], lock: LockMode.password);
    test('round-trips the settings, without the password', () async {
      SharedPreferences.setMockInitialValues({
        'blockLists': [list.toJson()],
        'focus_schedules': '[]',
        'isAlarmEnabled': true,
        'lockPasswordHash': 'secret',
      });
      final source = await createBackup();
      expect(source, isNot(contains('secret')));
      SharedPreferences.setMockInitialValues({});
      final settings = readBackup(source);
      expect(needsPassword(settings), isTrue);
      await restoreBackup(settings);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('blockLists'), [list.toJson()]);
      expect(prefs.getBool('isAlarmEnabled'), isTrue);
    });
    test('refuses anything else', () {
      String backup(String settings) => '{"app":"focus_on","version":1,"settings":$settings}';
      for (final source in [
        '',
        '[]',
        '{}',
        backup('{}'),
        backup('{"blockLists":[]}'),
        backup('{"blockLists":["nonsense"]}'),
        backup('{"blockLists":[1]}'),
        backup('{"blockLists":["{\\"id\\":\\"1\\"}"],"focus_schedules":"[{}]"}'),
      ]) {
        expect(() => readBackup(source), throwsFormatException, reason: source);
      }
    });
  });

  test('a forgotten password can be replaced after a day', () async {
    SharedPreferences.setMockInitialValues({});
    final locks = LockProvider();
    while (!locks.isLoaded) {
      await Future<void>.delayed(Duration.zero);
    }
    await locks.setPassword('first');
    expect(locks.passwordResetAt, isNull);
    await locks.startPasswordReset();
    expect(locks.passwordResetAt!.difference(DateTime.now()).inMinutes, closeTo(24 * 60, 1));
    await locks.setPassword('second');
    expect(locks.passwordResetAt, isNull);

    // Asked for long ago: does not stay usable forever.
    final old = DateTime.now().subtract(const Duration(hours: 25)).millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({'lockPasswordResetAt': old});
    await locks.reload();
    expect(locks.passwordResetAt, isNull);
  });
}
