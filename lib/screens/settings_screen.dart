import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/lock_mode.dart';
import '../providers/block_list_provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/lock_provider.dart';
import '../providers/schedule_provider.dart';
import '../services/backup.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/panel.dart';
import '../widgets/permission_dialog.dart';
import '../widgets/unlock.dart';

class SettingsScreen extends StatelessWidget {
  static const _languages = {'en': 'English', 'zh': '中文', 'ja': '日本語'};

  const SettingsScreen({super.key});

  /// Lock settings can only be changed by passing the strongest lock in force.
  Future<void> _guarded(BuildContext context, VoidCallback change) async {
    if (await requestUnlock(context, strongestLock(context), id: 'settings') && context.mounted) change();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageProvider>();
    final locks = context.watch<LockProvider>();
    final t = language.translate;
    final minutes = t('minutes_unit');
    final characters = t('characters');

    return Scaffold(
      appBar: AppBar(title: Text(t('settings'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                _heading(t('permissions')),
                const PermissionPanel(),
                _heading(t('lock_mode')),
                Panel(
                  children: [
                    PanelRow(
                      icon: lockIcon(LockMode.delay),
                      label: t('wait_length'),
                      detail: '${locks.delayMinutes} $minutes',
                      trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
                      onTap: () => _guarded(
                        context,
                        () => _pickNumber(
                          context,
                          LockProvider.delayChoices,
                          locks.delayMinutes,
                          minutes,
                          locks.setDelayMinutes,
                        ),
                      ),
                    ),
                    PanelRow(
                      icon: lockIcon(LockMode.randomText),
                      label: t('text_length'),
                      detail: '${locks.textLength} $characters',
                      trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
                      onTap: () => _guarded(
                        context,
                        () => _pickNumber(
                          context,
                          LockProvider.textLengthChoices,
                          locks.textLength,
                          characters,
                          locks.setTextLength,
                        ),
                      ),
                    ),
                    PanelRow(
                      icon: lockIcon(LockMode.password),
                      label: t('set_password'),
                      detail: locks.hasPassword ? t('password_set') : t('password_unset'),
                      trailing: const Icon(AppIcons.next, size: 18, color: AppColors.hint),
                      onTap: () => _guarded(context, () async {
                        // Changing it always needs the old one.
                        if (await requestUnlock(context, LockMode.password, id: 'password') && context.mounted) {
                          showSetPasswordDialog(context);
                        }
                      }),
                    ),
                    SwitchRow(
                      icon: AppIcons.guard,
                      label: t('guard'),
                      value: locks.isGuardOn,
                      onToggle: () =>
                          locks.isGuardOn ? _guarded(context, () => locks.setGuard(false)) : locks.setGuard(true),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(t('guard_desc'), style: AppText.detail),
                    ),
                  ],
                ),
                _heading(t('blocked_page')),
                Panel(
                  children: [
                    PanelRow(
                      icon: AppIcons.message,
                      label: t('blocked_message'),
                      detail: locks.blockedMessage.isEmpty ? t('blocked_message_empty') : locks.blockedMessage,
                      trailing: const Icon(AppIcons.next, size: 18, color: AppColors.hint),
                      onTap: () => showDialog<void>(context: context, builder: (_) => const _MessageDialog()),
                    ),
                  ],
                ),
                _heading(t('backup')),
                Panel(
                  children: [
                    PanelRow(
                      icon: AppIcons.export,
                      label: t('backup_save'),
                      detail: t('backup_save_detail'),
                      onTap: () => _saveBackup(context),
                    ),
                    PanelRow(
                      icon: AppIcons.import,
                      label: t('backup_restore'),
                      detail: t('backup_restore_detail'),
                      onTap: () => _guarded(context, () => _restoreBackup(context)),
                    ),
                  ],
                ),
                _heading(t('language')),
                Panel(
                  children: [
                    for (final MapEntry(:key, :value) in _languages.entries)
                      PanelRow(
                        label: value,
                        trailing: key == language.currentLanguage
                            ? const Icon(AppIcons.check, color: AppColors.blue)
                            : null,
                        onTap: () => language.changeLanguage(key),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _say(BuildContext context, String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(context.read<LanguageProvider>().translate(key))));

  Future<void> _saveBackup(BuildContext context) async {
    try {
      final path = await FilePicker.platform.saveFile(
        fileName: 'focus_on-backup.json',
        bytes: utf8.encode(await createBackup()),
      );
      if (path != null && context.mounted) _say(context, 'backup_saved');
    } on PlatformException catch (e) {
      debugPrint('Saving the backup failed: $e');
      if (context.mounted) _say(context, 'backup_failed');
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final Map<String, Object> settings;
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      final bytes = result?.files.single.bytes;
      if (bytes == null) return;
      settings = readBackup(utf8.decode(bytes));
    } on Exception catch (e) {
      debugPrint('Unreadable backup: $e');
      if (context.mounted) _say(context, 'backup_invalid');
      return;
    }
    if (!context.mounted) return;
    // A schedule may have started while the file was being chosen.
    if (!await requestUnlock(context, strongestLock(context), id: 'settings') || !context.mounted) return;

    final focus = context.read<FocusProvider>();
    final locks = context.read<LockProvider>();
    final language = context.read<LanguageProvider>();
    final lists = context.read<BlockListProvider>();
    final schedules = context.read<ScheduleProvider>();
    await restoreBackup(settings);
    await Future.wait([language.reload(), lists.reload(), schedules.reload(), locks.reload()]);
    // Only now, as a schedule still running starts again at once.
    if (focus.isSessionActive) focus.stopFocus();
    await focus.reload();
    if (!context.mounted) return;
    _say(context, 'backup_restored');
    if (needsPassword(settings) && !locks.hasPassword) await showSetPasswordDialog(context);
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(text, style: AppText.section),
  );

  void _pickNumber(BuildContext context, List<int> choices, int current, String unit, ValueChanged<int> onPicked) {
    showRowSheet(
      context,
      (sheet) => [
        for (final choice in choices)
          PanelRow(
            label: '$choice $unit',
            trailing: choice == current ? const Icon(AppIcons.check, color: AppColors.blue) : null,
            onTap: () {
              Navigator.pop(sheet);
              onPicked(choice);
            },
          ),
      ],
    );
  }
}

class _MessageDialog extends StatefulWidget {
  const _MessageDialog();

  @override
  State<_MessageDialog> createState() => _MessageDialogState();
}

class _MessageDialogState extends State<_MessageDialog> {
  late final _controller = TextEditingController(text: context.read<LockProvider>().blockedMessage);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return AlertDialog(
      title: Text(t('blocked_message')),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        maxLines: null,
        style: AppText.body.copyWith(color: AppColors.ink),
        decoration: InputDecoration(hintText: t('blocked_message_hint')),
      ),
      actions: [
        AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(context)),
        AppButton(
          label: t('save'),
          onPressed: () {
            context.read<LockProvider>().setBlockedMessage(_controller.text);
            Navigator.pop(context);
          },
        ),
      ],
    );
  }
}
