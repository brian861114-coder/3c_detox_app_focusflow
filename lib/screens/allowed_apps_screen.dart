import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/installed_app.dart';
import '../providers/block_list_provider.dart';
import '../providers/language_provider.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker.dart';
import '../widgets/panel.dart';
import '../widgets/unlock.dart';

/// Apps that stay usable while the whole phone is locked.
class AllowedAppsScreen extends StatelessWidget {
  const AllowedAppsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final lists = context.watch<BlockListProvider>();

    return Scaffold(
      appBar: AppBar(title: Text(t('allowed_apps'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 16),
                          child: Panel(
                            children: [
                              PanelRow(
                                icon: AppIcons.phone,
                                label: t('always_allowed'),
                                detail: t('always_allowed_detail'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      AppPicker(
                        selected: lists.allowedApps,
                        color: AppColors.green,
                        onToggle: (app) => _toggle(context, app),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Allowing one more app loosens a running whole-phone schedule.
  Future<void> _toggle(BuildContext context, InstalledApp app) async {
    final lists = context.read<BlockListProvider>();
    final isAdding = !lists.allowedApps.contains(app.packageName);
    if (isAdding && !await requestUnlock(context, wholePhoneLock(context), id: 'allowed')) return;
    lists.toggleAllowed(app.packageName);
  }
}
