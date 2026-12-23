import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/installed_app.dart';
import '../providers/language_provider.dart';
import '../services/native_bridge.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'page_body.dart';
import 'panel.dart';

/// Sliver with a search field and a switch for every installed app.
class AppPicker extends StatefulWidget {
  final Set<String> selected;

  /// Colour of a switch that is on.
  final Color color;
  final ValueChanged<InstalledApp> onToggle;
  final ValueChanged<List<InstalledApp>>? onLoaded;

  const AppPicker({
    super.key,
    required this.selected,
    required this.color,
    required this.onToggle,
    this.onLoaded,
  });

  @override
  State<AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<AppPicker> {
  /// Null while loading.
  List<InstalledApp>? _apps;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final apps = await NativeBridge.getInstalledApps();
    if (!mounted) return;
    setState(() => _apps = _selectedFirst(apps));
    widget.onLoaded?.call(apps);
  }

  /// Sorted on load and on search, not on every toggle, so rows never jump
  /// away from the finger.
  List<InstalledApp> _selectedFirst(List<InstalledApp> apps) {
    final selected = {...widget.selected};
    int rank(InstalledApp app) => selected.contains(app.packageName) ? 0 : 1;
    return [...apps]..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  }

  void _search(String query) {
    setState(() {
      _query = query;
      if (_apps case final apps?) _apps = _selectedFirst(apps);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final visible = _apps?.where((app) => app.matches(_query)).toList();
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              onChanged: _search,
              style: AppText.body.copyWith(color: AppColors.ink),
              decoration: InputDecoration(
                hintText: t('search_apps'),
                prefixIcon: const Icon(AppIcons.search, color: AppColors.hint),
              ),
            ),
          ),
        ),
        if (visible == null)
          const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()))
        else if (visible.isEmpty)
          SliverToBoxAdapter(child: EmptyMessage(t('no_apps')))
        else
          DecoratedSliver(
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
            sliver: SliverList.separated(
              itemCount: visible.length,
              separatorBuilder: (_, _) => const Divider(indent: 16),
              itemBuilder: (_, index) => _row(visible[index]),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Widget _row(InstalledApp app) {
    return MergeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: PanelRow(
          label: app.name,
          detail: app.packageName,
          onTap: () => widget.onToggle(app),
          trailing: CupertinoSwitch(
            value: widget.selected.contains(app.packageName),
            activeTrackColor: widget.color,
            onChanged: (_) => widget.onToggle(app),
          ),
        ),
      ),
    );
  }
}
