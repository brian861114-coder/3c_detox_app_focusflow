import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../providers/music_provider.dart';
import '../screens/music_list_screen.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'panel.dart';

/// Music switch; when on, the playlist, shuffle and add/play actions.
class MusicPanel extends StatelessWidget {
  const MusicPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final music = context.watch<MusicProvider>();
    final isSessionActive = context.select((FocusProvider p) => p.isSessionActive);

    return Panel(
      children: [
        SwitchRow(
          icon: AppIcons.music,
          label: t('music_player'),
          value: music.isEnabled,
          onToggle: music.toggleEnabled,
        ),
        if (music.isEnabled) ...[
          PanelRow(
            icon: AppIcons.playlist,
            label: t('music_list'),
            detail: music.paths.isEmpty
                ? t('none_selected')
                : t('music_count', arguments: {'count': '${music.paths.length}'}),
            trailing: const Icon(AppIcons.next, size: 18, color: AppColors.hint),
            onTap: () => Navigator.push(context, CupertinoPageRoute<void>(builder: (_) => const MusicListScreen())),
          ),
          if (!isSessionActive)
            PanelRow(icon: AppIcons.add, label: t('select_music'), onTap: () => _showSourceSheet(context))
          else if (music.paths.isNotEmpty)
            PanelRow(
              icon: AppIcons.play,
              label: t('select_to_play'),
              onTap: () => _showTrackSheet(context),
            ),
          SwitchRow(
            icon: AppIcons.shuffle,
            label: t('shuffle_mode'),
            value: music.isShuffle,
            onToggle: music.toggleShuffle,
          ),
        ],
      ],
    );
  }

  void _showSourceSheet(BuildContext context) {
    final t = context.read<LanguageProvider>().translate;
    final music = context.read<MusicProvider>();
    showRowSheet(
      context,
      (sheet) => [
        PanelRow(
          icon: AppIcons.file,
          label: t('select_files'),
          onTap: () async {
            Navigator.pop(sheet);
            final result = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
            if (result != null) music.addPaths(result.paths.whereType<String>());
          },
        ),
        PanelRow(
          icon: AppIcons.folder,
          label: t('import_folder'),
          onTap: () async {
            Navigator.pop(sheet);
            final directory = await FilePicker.platform.getDirectoryPath();
            if (directory != null) music.addFromDirectory(directory);
          },
        ),
        if (music.paths.isNotEmpty)
          PanelRow(
            icon: AppIcons.delete,
            label: t('clear_music'),
            onTap: () {
              Navigator.pop(sheet);
              music.clear();
            },
          ),
      ],
    );
  }

  void _showTrackSheet(BuildContext context) {
    final music = context.read<MusicProvider>();
    showRowSheet(
      context,
      (sheet) => [
        for (final (index, path) in music.paths.indexed)
          PanelRow(
            icon: index == music.currentIndex ? AppIcons.play : AppIcons.music,
            label: trackName(path),
            onTap: () {
              music.playTrack(index);
              Navigator.pop(sheet);
            },
          ),
      ],
    );
  }
}
