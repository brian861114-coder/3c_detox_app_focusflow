import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_flow/app.dart';
import 'package:focus_flow/models/block_list.dart';
import 'package:focus_flow/models/focus_session.dart';
import 'package:focus_flow/models/lock_mode.dart';
import 'package:focus_flow/models/schedule.dart';
import 'package:focus_flow/providers/block_list_provider.dart';
import 'package:focus_flow/providers/focus_provider.dart';
import 'package:focus_flow/providers/schedule_provider.dart';
import 'package:focus_flow/services/app_clock.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, [
    Map<String, Object> prefs = const {},
    Map<String, Object? Function()> native = const {},
  ]) async {
    addTearDown(AppClock.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('focus_flow/native'),
      (call) async => native[call.method]?.call(),
    );
    SharedPreferences.setMockInitialValues({'language_code': 'zh', 'has_seen_permissions': true, ...prefs});
    await tester.pumpWidget(const FocusFlowRoot());
    await tester.pumpAndSettle();
  }

  T provider<T>(WidgetTester tester) => tester.element(find.byType(Scaffold).first).read<T>();

  testWidgets('first launch asks for permissions once', (tester) async {
    await pumpApp(tester, {'has_seen_permissions': false});
    expect(find.text('需要授權'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('需要授權'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('has_seen_permissions'), isTrue);
  });

  testWidgets('a session can be started and given up', (tester) async {
    await pumpApp(tester);
    expect(find.text('30:00'), findsOneWidget);
    await tester.tap(find.text('開始專注'));
    await tester.pump();
    expect(find.text('專注模式運行中'), findsOneWidget);
    expect(provider<BlockListProvider>(tester).isLocked, isTrue);
    await tester.tap(find.text('放棄'));
    await tester.pump();
    expect(find.text('開始專注'), findsOneWidget);
    expect(provider<BlockListProvider>(tester).isLocked, isFalse);
  });

  testWidgets('strict mode refuses giving up while focusing', (tester) async {
    await pumpApp(tester, {'isStrictMode': true});
    await tester.tap(find.text('開始專注'));
    await tester.pump();
    expect(find.text('放棄'), findsNothing);
    await tester.tap(find.text('時間到才解鎖'));
    await tester.pump();
    expect(find.textContaining('不能解鎖'), findsOneWidget);
    final focus = provider<FocusProvider>(tester);
    expect(focus.isSessionActive, isTrue);
    focus.stopFocus();
    await tester.pumpAndSettle();
  });

  testWidgets('the focus length can be changed', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('30:00'));
    await tester.pumpAndSettle();
    tester
        .widget<CupertinoTimerPicker>(find.byType(CupertinoTimerPicker))
        .onTimerDurationChanged(const Duration(minutes: 45));
    await tester.tap(find.text('確認'));
    await tester.pumpAndSettle();
    expect(find.text('45:00'), findsOneWidget);
  });

  testWidgets('a schedule can be added from the form', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('排程'));
    await tester.pumpAndSettle();
    expect(find.text('還沒有排程'), findsOneWidget);
    await tester.tap(find.text('新增排程'));
    await tester.pumpAndSettle();
    // Not today or yesterday, so the new schedule never starts during the test.
    final today = DateTime.now().weekday;
    final days = [(today + 1) % 7 + 1, (today + 3) % 7 + 1];
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    for (final day in days) {
      await tester.tap(find.text(names[day - 1]));
    }
    await tester.pump();
    await tester.tap(find.text('新增排程').last);
    await tester.pumpAndSettle();
    expect(find.text('08:00 – 09:00'), findsOneWidget);
    final summary = '${(days..sort()).map((d) => names[d - 1]).join(' ')} · 1 小時';
    expect(find.text(summary), findsOneWidget);

    // Editing keeps what is not touched, and does not add a second schedule.
    final schedules = provider<ScheduleProvider>(tester);
    final id = schedules.schedules.single.id;
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('持續時間'));
    await tester.pumpAndSettle();
    tester
        .widget<CupertinoTimerPicker>(find.byType(CupertinoTimerPicker))
        .onTimerDurationChanged(const Duration(hours: 2, minutes: 30));
    await tester.tap(find.text('確認'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(find.text('08:00 – 10:30'), findsOneWidget);
    expect(schedules.schedules.single.id, id);
    expect(schedules.schedules.single.weekdays, days);
  });

  /// A strict schedule on the default list that is running now, ending in an hour or more.
  Map<String, Object> runningSchedule() => {
        'focus_schedules': jsonEncode([
          FocusSchedule(
            id: 's',
            weekdays: const [1, 2, 3, 4, 5, 6, 7],
            startHour: DateTime.now().hour,
            startMinute: 0,
            durationMinutes: 120,
          ).toJson(),
        ]),
      };

  testWidgets('a running strict schedule starts at once and cannot be withdrawn', (tester) async {
    await pumpApp(tester, runningSchedule());
    final focus = provider<FocusProvider>(tester);
    expect(focus.session?.scheduleId, 's');
    expect(focus.activeLock, LockMode.strict);
    // Even without the session it is back immediately, leaving no gap.
    focus.stopFocus();
    expect(focus.isSessionActive, isTrue);

    await tester.tap(find.text('排程'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.trash).first);
    await tester.pump();
    expect(find.text('時間到之前不能解鎖'), findsOneWidget);
    final schedules = provider<ScheduleProvider>(tester);
    expect(schedules.schedules, hasLength(1));
    ScaffoldMessenger.of(tester.element(find.text('編輯'))).clearSnackBars();
    await tester.pump();
    await tester.tap(find.text('編輯'));
    await tester.pump();
    expect(find.text('編輯排程'), findsNothing);

    schedules.removeSchedule('s');
    focus.stopFocus();
    expect(focus.isSessionActive, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('a locked always-on list needs the challenge to change its lock', (tester) async {
    final list = BlockList(id: '1', name: '論壇', sites: ['x.com'], isAlwaysOn: true, lock: LockMode.delay);
    await pumpApp(tester, {'blockLists': [list.toJson()]});
    await tester.tap(find.text('封鎖名單'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('論壇').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('解鎖方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('輸入隨機文字'));
    await tester.pumpAndSettle();
    expect(find.text('開始等待'), findsOneWidget);
    expect(provider<BlockListProvider>(tester).find('1')!.lock, LockMode.delay);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('additions reach the running session, removals do not', (tester) async {
    await pumpApp(tester);
    final lists = provider<BlockListProvider>(tester);
    final focus = provider<FocusProvider>(tester);
    lists.edit(lists.activeId, (list) => list.sites.add('x.com'));
    focus.startFocus();
    lists.edit(lists.activeId, (list) => list.sites = ['ptt.cc']);
    expect(focus.session!.blockedSites, ['x.com', 'ptt.cc']);
    focus.stopFocus();
    await tester.pumpAndSettle();
  });

  testWidgets('locking the whole phone strictly asks first and keeps the allowed apps', (tester) async {
    await pumpApp(tester, {
      'lockMode': 'strict',
      'allowedApps': ['line'],
    });
    await tester.tap(find.text('封鎖範圍'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('整機鎖定'));
    await tester.pumpAndSettle();
    expect(find.text('允許的 App'), findsOneWidget);
    final focus = provider<FocusProvider>(tester);
    await tester.tap(find.text('開始專注'));
    await tester.pumpAndSettle();
    expect(find.text('要鎖定整支手機嗎？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(focus.isSessionActive, isFalse);
    await tester.tap(find.text('開始專注'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('開始專注').last);
    await tester.pump(const Duration(seconds: 1));
    expect(focus.session!.allowedApps, ['line']);
    expect(FocusSession.fromJson(focus.session!.toJson()).allowedApps, ['line']);
    focus.stopFocus();
    await tester.pumpAndSettle();
  });

  testWidgets('a schedule blocks without rests or music unless asked', (tester) async {
    final now = DateTime.now();
    final schedule = FocusSchedule(
      id: 's', weekdays: const [1, 2, 3, 4, 5, 6, 7], startHour: now.hour, startMinute: 0, durationMinutes: 180);
    await pumpApp(tester, {'focus_schedules': jsonEncode([schedule.toJson()]), 'isPomodoroMode': true});
    final focus = provider<FocusProvider>(tester);
    expect(focus.session!.focusPeriods(), hasLength(1));
    provider<ScheduleProvider>(tester).removeSchedule('s');
    focus.stopFocus();
    await tester.pumpAndSettle();
  });

  testWidgets('a changed clock closes the app, and time keeps its pace', (tester) async {
    final real = DateTime.now().subtract(const Duration(hours: 5));
    var isTampered = true;
    await pumpApp(tester, {}, {'getClock': () => {'millis': real.millisecondsSinceEpoch, 'isTampered': isTampered}});
    expect(find.text('手機時間被改過'), findsOneWidget);
    expect(AppClock.now().difference(real).inMinutes, 0);
    isTampered = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('手機時間被改過'), findsNothing);
  });

  testWidgets('a tile starts a whole-phone session once', (tester) async {
    final actions = <String?>['wholePhone'];
    await pumpApp(tester, {'allowedApps': ['line']}, {
      'takeLaunchAction': () => actions.isEmpty ? null : actions.removeLast(),
    });
    final focus = provider<FocusProvider>(tester);
    expect(focus.session!.allowedApps, ['line']);
    expect(focus.isWholePhone, isFalse);
    focus.stopFocus();
    await tester.pumpAndSettle();
  });

  testWidgets('no page overflows on a small phone, in any language', (tester) async {
    for (final (code, tabs) in [
      ('en', ['Schedules', 'Block Lists']),
      ('ja', ['スケジュール', 'ブロックリスト']),
    ]) {
      await pumpApp(tester, {'language_code': code, 'isMusicEnabled': true});
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      for (final tab in tabs) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
