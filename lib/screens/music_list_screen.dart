import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../providers/music_provider.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/panel.dart';

class MusicListScreen extends StatelessWidget {
  const MusicListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicProvider>();
    final t = context.watch<LanguageProvider>().translate;

    return Scaffold(
      appBar: AppBar(title: Text(t('music_list'))),
      body: music.paths.isEmpty
          ? Center(child: EmptyMessage(t('none_selected')))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Panel(
                  children: [
                    for (final path in music.paths)
                      PanelRow(
                        icon: AppIcons.music,
                        label: trackName(path),
                        detail: path,
                        trailing: IconButton(
                          icon: const Icon(AppIcons.delete, color: AppColors.red),
                          tooltip: t('delete'),
                          onPressed: () => music.removePath(path),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}
