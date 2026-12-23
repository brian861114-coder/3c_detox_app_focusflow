import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/block_list.dart';
import '../providers/block_list_provider.dart';
import '../providers/language_provider.dart';
import '../providers/schedule_provider.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/page_body.dart';
import '../widgets/panel.dart';
import '../widgets/unlock.dart';
import 'block_list_editor_screen.dart';

/// "3 apps · 5 sites · Adult websites · Always blocked".
String blockListSummary(BlockList list, String Function(String, {Map<String, String> arguments}) t) => [
      t('app_count', arguments: {'count': '${list.apps.length}'}),
      t('site_count', arguments: {'count': '${list.sites.length}'}),
      if (list.blocksAdult) t('adult_content'),
      if (list.isAlwaysOn) t('always_on'),
    ].join(' · ');

class BlockListsPage extends StatelessWidget {
  const BlockListsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final blockLists = context.watch<BlockListProvider>();
    final schedules = context.watch<ScheduleProvider>();

    return PageBody(
      title: t('block_lists'),
      footer: AppButton(
        label: t('create_new_list'),
        icon: AppIcons.add,
        large: true,
        onPressed: () {
          final id = blockLists.create(languageCode: context.read<LanguageProvider>().currentLanguage);
          _openEditor(context, id);
        },
      ),
      children: [
        Panel(
          children: [
            for (final list in blockLists.lists)
              PanelRow(
                icon: AppIcons.block,
                label: list.name,
                detail: [
                  blockListSummary(list, t),
                  if (schedules.schedulesUsing(list.id).isNotEmpty) t('used_by_schedules'),
                ].join(' · '),
                onTap: () => _openEditor(context, list.id),
                // Hidden mid-session, when deleting is refused, so the schedule
                // warning never disables schedules for nothing.
                trailing: blockLists.canDelete
                    ? IconButton(
                        icon: const Icon(AppIcons.delete, color: AppColors.red),
                        tooltip: t('delete'),
                        onPressed: () async {
                          if (await _confirmDelete(context, list)) blockLists.delete(list.id);
                        },
                      )
                    : const Icon(AppIcons.next, size: 18, color: AppColors.hint),
              ),
          ],
        ),
      ],
    );
  }

  void _openEditor(BuildContext context, String id) {
    Navigator.push(context, CupertinoPageRoute<void>(builder: (_) => BlockListEditorScreen(blockListId: id)));
  }

  /// Deleting needs the list's unlock challenge, and a warning when it turns off
  /// schedules. Returns whether to go ahead.
  Future<bool> _confirmDelete(BuildContext context, BlockList list) async {
    if (!await requestUnlock(context, listLock(context, list.id), id: list.id) || !context.mounted) return false;
    final schedules = context.read<ScheduleProvider>();
    final affected = schedules.schedulesUsing(list.id);
    if (affected.isEmpty) return true;

    final t = context.read<LanguageProvider>().translate;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('blocklist_in_use_warning')),
        content: Text(
          t('delete_list_desc', arguments: {
            'schedules': affected.map((s) => '• ${s.startLabel}').join('\n'),
          }),
        ),
        actions: [
          AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(context, false)),
          AppButton(label: t('confirm'), tone: ButtonTone.danger, onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (confirmed != true) return false;
    schedules.onBlockListDeleted(list.id);
    return true;
  }
}
