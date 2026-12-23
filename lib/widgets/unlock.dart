import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/lock_mode.dart';
import '../providers/block_list_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/lock_provider.dart';
import '../providers/schedule_provider.dart';
import '../services/app_clock.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'panel.dart';

const _lockIcons = {
  LockMode.none: AppIcons.unlocked,
  LockMode.delay: AppIcons.hourglass,
  LockMode.randomText: AppIcons.typing,
  LockMode.password: AppIcons.password,
  LockMode.strict: AppIcons.locked,
};

IconData lockIcon(LockMode mode) => _lockIcons[mode]!;

/// The lock protecting block list [id] right now: from being always on, from a
/// running schedule, or from the running session.
LockMode listLock(BuildContext context, String id) {
  final lists = context.read<BlockListProvider>();
  final list = lists.find(id);
  final running = context.read<ScheduleProvider>().runningAt(AppClock.now());
  return LockMode.strongest([
    if (list != null && list.isAlwaysOn) list.lock,
    for (final schedule in running)
      if (lists.resolve(schedule.blockListId)?.id == id) schedule.lock,
  ]);
}

/// The lock on choosing another default list: running schedules may follow it.
LockMode defaultListLock(BuildContext context) {
  final lists = context.read<BlockListProvider>();
  return LockMode.strongest([
    for (final schedule in context.read<ScheduleProvider>().runningAt(AppClock.now()))
      if (lists.find(schedule.blockListId) == null) schedule.lock,
  ]);
}

/// The lock on allowing more apps: whole-phone schedules running now.
LockMode wholePhoneLock(BuildContext context) => LockMode.strongest([
  for (final schedule in context.read<ScheduleProvider>().runningAt(AppClock.now()))
    if (schedule.isWholePhone) schedule.lock,
]);

/// Sheet to choose between the block list and the whole phone.
Future<void> pickScope(BuildContext context, {required bool isWholePhone, required ValueChanged<bool> onPicked}) {
  final t = context.read<LanguageProvider>().translate;
  return showRowSheet(
    context,
    (sheet) => [
      for (final (value, icon, key) in const [
        (false, AppIcons.block, 'scope_list'),
        (true, AppIcons.wholePhone, 'scope_phone'),
      ])
        PanelRow(
          icon: icon,
          label: t(key),
          detail: t('${key}_detail'),
          trailing: value == isWholePhone ? const Icon(AppIcons.check, color: AppColors.blue) : null,
          onTap: () {
            Navigator.pop(sheet);
            onPicked(value);
          },
        ),
    ],
  );
}

/// The strongest lock anywhere, guarding the lock settings themselves.
LockMode strongestLock(BuildContext context) {
  final focus = context.read<FocusProvider>();
  return LockMode.strongest([
    focus.activeLock,
    for (final list in context.read<BlockListProvider>().lists)
      if (list.isAlwaysOn) list.lock,
    for (final schedule in context.read<ScheduleProvider>().runningAt(AppClock.now())) schedule.lock,
  ]);
}

/// Runs the challenge of [mode] and returns whether it was passed.
/// [id] names what is locked, so each waiting period belongs to one thing.
Future<bool> requestUnlock(BuildContext context, LockMode mode, {required String id}) async {
  final locks = context.read<LockProvider>();
  // A password lock without a password would be impossible to open.
  if (mode == LockMode.none || (mode == LockMode.password && !locks.hasPassword)) return true;
  if (mode == LockMode.strict) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.read<LanguageProvider>().translate('strict_locked')),
          duration: const Duration(seconds: 2),
        ),
      );
    return false;
  }
  final passed = await showDialog<bool>(
    context: context,
    builder: (_) => switch (mode) {
      LockMode.delay => _DelayDialog(id: id),
      LockMode.randomText => const _TypingDialog(),
      _ => const _PasswordDialog(),
    },
  );
  return passed ?? false;
}

/// Sheet to choose a lock. Asks for a password first when none exists yet.
Future<void> pickLockMode(
  BuildContext context, {
  required LockMode current,
  required ValueChanged<LockMode> onPicked,
  List<LockMode> modes = LockMode.values,
}) {
  final t = context.read<LanguageProvider>().translate;
  final locks = context.read<LockProvider>();
  return showRowSheet(
    context,
    (sheet) => [
      for (final mode in modes)
        PanelRow(
          icon: lockIcon(mode),
          label: t('lock_${mode.name}'),
          detail: lockDetail(mode, locks, t),
          trailing: mode == current ? const Icon(AppIcons.check, color: AppColors.blue) : null,
          onTap: () async {
            Navigator.pop(sheet);
            if (mode == LockMode.password && !locks.hasPassword && !await showSetPasswordDialog(context)) return;
            onPicked(mode);
          },
        ),
    ],
  );
}

String? lockDetail(LockMode mode, LockProvider locks, String Function(String, {Map<String, String> arguments}) t) =>
    switch (mode) {
      LockMode.delay => t('lock_delay_detail', arguments: {'count': '${locks.delayMinutes}'}),
      LockMode.randomText => t('lock_text_detail', arguments: {'count': '${locks.textLength}'}),
      _ => null,
    };

/// Returns whether a password was saved.
Future<bool> showSetPasswordDialog(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _SetPasswordDialog()) ?? false;

class _TypingDialog extends StatefulWidget {
  const _TypingDialog();

  @override
  State<_TypingDialog> createState() => _TypingDialogState();
}

class _TypingDialogState extends State<_TypingDialog> {
  late final _target = context.read<LockProvider>().randomText();
  String _typed = '';

  /// In groups of five, to keep one's place while typing.
  String get _grouped => _target.replaceAllMapped(RegExp('.{1,5}'), (match) => '${match[0]} ').trim();

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final isWrong = !_target.startsWith(_typed);
    return AlertDialog(
      title: Text(t('unlock')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('unlock_text_desc')),
            const SizedBox(height: 10),
            Text(
              _grouped,
              style: AppText.body.copyWith(fontFamily: 'monospace', color: AppColors.ink),
            ),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              // No pasting.
              enableInteractiveSelection: false,
              maxLines: null,
              style: AppText.body.copyWith(color: AppColors.ink),
              decoration: InputDecoration(
                counterText: '${_typed.length} / ${_target.length}',
                counterStyle: AppText.detail.copyWith(color: isWrong ? AppColors.redText : AppColors.ink),
              ),
              onChanged: (value) {
                final typed = value.replaceAll(RegExp(r'\s'), '').toLowerCase();
                // Real typing adds a character at a time; a jump means it was pasted.
                setState(() => _typed = typed.length > _typed.length + 3 ? '' : typed);
              },
            ),
          ],
        ),
      ),
      actions: _actions(context, t, onUnlock: _typed == _target ? () => Navigator.pop(context, true) : null),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  String _password = '';
  bool _isWrong = false;

  void _submit() {
    final locks = context.read<LockProvider>();
    if (locks.checkPassword(_password)) {
      locks.cancelPasswordReset();
      Navigator.pop(context, true);
    } else {
      setState(() => _isWrong = true);
    }
  }

  /// Starts the wait for a new password, says when it ends, or sets one.
  Widget _forgotten(String Function(String, {Map<String, String> arguments}) t) {
    final locks = context.watch<LockProvider>();
    final at = locks.passwordResetAt;
    if (at != null && AppClock.now().isBefore(at)) {
      final time = '${at.month}/${at.day} ${TimeOfDay.fromDateTime(at).format24()}';
      return Text(t('password_reset_wait', arguments: {'time': time}));
    }
    return TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        foregroundColor: AppColors.blueText,
        textStyle: AppText.detail,
      ),
      onPressed: at == null ? locks.startPasswordReset : () => showSetPasswordDialog(context),
      child: Text(t(at == null ? 'password_forgotten' : 'password_reset')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return AlertDialog(
      title: Text(t('unlock')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('unlock_password_desc')),
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            obscureText: true,
            style: AppText.body.copyWith(color: AppColors.ink),
            decoration: InputDecoration(errorText: _isWrong ? t('wrong_password') : null),
            onChanged: (value) => setState(() {
              _password = value;
              _isWrong = false;
            }),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 4),
          _forgotten(t),
        ],
      ),
      actions: _actions(context, t, onUnlock: _password.isEmpty ? null : _submit),
    );
  }
}

class _DelayDialog extends StatefulWidget {
  final String id;
  const _DelayDialog({required this.id});

  @override
  State<_DelayDialog> createState() => _DelayDialogState();
}

class _DelayDialogState extends State<_DelayDialog> {
  late final Timer _ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _ticker;
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final locks = context.watch<LockProvider>();
    final ready = locks.readyAt(widget.id);
    final isReady = ready != null && !AppClock.now().isBefore(ready);
    return AlertDialog(
      title: Text(t('unlock')),
      content: Text(
        ready == null
            ? t('unlock_delay_start', arguments: {'count': '${locks.delayMinutes}'})
            : t('unlock_delay_wait', arguments: {'time': TimeOfDay.fromDateTime(ready).format24()}),
      ),
      actions: ready == null
          ? [
              AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(context, false)),
              AppButton(label: t('start_waiting'), onPressed: () => locks.startWaiting(widget.id)),
            ]
          : _actions(
              context,
              t,
              onUnlock: isReady
                  ? () {
                      locks.clearWait(widget.id);
                      Navigator.pop(context, true);
                    }
                  : null,
            ),
    );
  }
}

class _SetPasswordDialog extends StatefulWidget {
  const _SetPasswordDialog();

  @override
  State<_SetPasswordDialog> createState() => _SetPasswordDialogState();
}

class _SetPasswordDialogState extends State<_SetPasswordDialog> {
  String _password = '';

  Future<void> _save() async {
    await context.read<LockProvider>().setPassword(_password);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return AlertDialog(
      title: Text(t('set_password')),
      // Shown in clear: there is no way to recover a mistyped password.
      content: TextField(
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        style: AppText.body.copyWith(color: AppColors.ink),
        decoration: InputDecoration(hintText: t('password_hint')),
        onChanged: (value) => setState(() => _password = value),
      ),
      actions: [
        AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(context, false)),
        AppButton(label: t('confirm'), onPressed: _password.length < 4 ? null : _save),
      ],
    );
  }
}

List<Widget> _actions(BuildContext context, String Function(String) t, {required VoidCallback? onUnlock}) => [
  AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(context, false)),
  AppButton(label: t('unlock'), tone: ButtonTone.danger, onPressed: onUnlock),
];

extension TimeOfDay24 on TimeOfDay {
  String format24() => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
