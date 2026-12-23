import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/block_list.dart';
import '../models/block_presets.dart';
import '../models/installed_app.dart';
import '../models/lock_mode.dart';
import '../models/site_rule.dart';
import '../providers/block_list_provider.dart';
import '../providers/language_provider.dart';
import '../providers/lock_provider.dart';
import '../services/native_bridge.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker.dart';
import '../widgets/panel.dart';
import '../widgets/unlock.dart';

/// Names a block list and picks its websites, apps and always-on settings.
///
/// Making a list stricter is always allowed; loosening it while it is locked
/// needs the unlock challenge, which then holds for a few minutes.
class BlockListEditorScreen extends StatefulWidget {
  final String blockListId;
  const BlockListEditorScreen({super.key, required this.blockListId});

  @override
  State<BlockListEditorScreen> createState() => _BlockListEditorScreenState();
}

class _BlockListEditorScreenState extends State<BlockListEditorScreen> {
  static const _minuteChoices = [0, 5, 10, 15, 30, 45, 60, 90, 120];
  static const _openChoices = [0, 1, 2, 3, 5, 10, 15, 20];
  static const _passedFor = Duration(minutes: 5);
  static const _pagePadding = EdgeInsets.symmetric(horizontal: 16);

  late final BlockListProvider _blockLists = context.read();
  late final _nameController = TextEditingController(text: _blockLists.find(widget.blockListId)?.name);
  final _siteController = TextEditingController();

  /// Null while loading.
  List<InstalledApp>? _apps;
  Map<String, ({int seconds, int opens})> _usage = const {};

  /// The lock last passed and when. Forgotten when the app is left.
  (LockMode, DateTime)? _passed;
  late final _lifecycle = AppLifecycleListener(onHide: () => _passed = null);

  @override
  void initState() {
    super.initState();
    _lifecycle;
    NativeBridge.getUsage().then((usage) {
      if (mounted) setState(() => _usage = usage);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _nameController.dispose();
    _siteController.dispose();
    super.dispose();
  }

  void _edit(void Function(BlockList) change) => _blockLists.edit(widget.blockListId, change);

  Future<void> _loosen(void Function(BlockList) change) async {
    final lock = listLock(context, widget.blockListId);
    final isStillPassed = switch (_passed) {
      (final mode, final time) => mode == lock && DateTime.now().difference(time) < _passedFor,
      null => false,
    };
    if (!isStillPassed) {
      if (!await requestUnlock(context, lock, id: widget.blockListId) || !mounted) return;
      _passed = (lock, DateTime.now());
    }
    _edit(change);
  }

  void _addSite(String input) {
    final site = normalizeSite(input);
    if (site == null) return;
    _edit((list) => list.sites.contains(site) ? null : list.sites.add(site));
    _siteController.clear();
  }

  void _toggleApp(InstalledApp app) {
    final isBlocked = _blockLists.find(widget.blockListId)?.apps.contains(app.packageName) ?? false;
    isBlocked ? _loosen((list) => list.apps.remove(app.packageName)) : _edit((list) => list.apps.add(app.packageName));
  }

  bool _hasPreset(BlockList list, BlockPreset preset) =>
      preset.sites.every(list.sites.contains) && preset.packagesIn(_apps ?? const []).every(list.apps.contains);

  void _togglePreset(BlockList list, BlockPreset preset) {
    final packages = preset.packagesIn(_apps ?? const []).toList();
    if (_hasPreset(list, preset)) {
      _loosen((list) {
        list.sites.removeWhere(preset.sites.contains);
        list.apps.removeWhere(packages.contains);
      });
    } else {
      _edit((list) {
        list.sites = {...list.sites, ...preset.sites}.toList();
        list.apps = {...list.apps, ...packages}.toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    final list = context.watch<BlockListProvider>().find(widget.blockListId);
    if (list == null) return const Scaffold();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${t('app_count', arguments: {'count': '${list.apps.length}'})} · '
          '${t('site_count', arguments: {'count': '${list.sites.length}'})}',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: _pagePadding,
                  sliver: SliverList.list(
                    children: [
                      const SizedBox(height: 8),
                      TextField(
                        controller: _nameController,
                        onChanged: (name) => _blockLists.rename(widget.blockListId, name),
                        style: AppText.section.copyWith(color: AppColors.ink),
                        decoration: InputDecoration(hintText: t('list_name_hint')),
                      ),
                      const SizedBox(height: 16),
                      _alwaysOnPanel(list),
                      _heading(t('quick_add')),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [for (final preset in blockPresets) _presetChip(list, preset)],
                      ),
                      _heading(t('sites')),
                      _sitesPanel(list),
                      _heading(t('apps')),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: _pagePadding,
                  sliver: AppPicker(
                    selected: list.apps.toSet(),
                    color: AppColors.red,
                    onToggle: _toggleApp,
                    onLoaded: (apps) => setState(() => _apps = apps),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(text, style: AppText.section),
  );

  Widget _alwaysOnPanel(BlockList list) {
    final t = context.watch<LanguageProvider>().translate;
    final locks = context.watch<LockProvider>();
    final usage = _usage[list.id] ?? (seconds: 0, opens: 0);
    return Panel(
      children: [
        SwitchRow(
          icon: AppIcons.alwaysOn,
          label: t('always_on'),
          detail: t('always_on_detail'),
          value: list.isAlwaysOn,
          onToggle: () =>
              list.isAlwaysOn ? _loosen((list) => list.isAlwaysOn = false) : _edit((list) => list.isAlwaysOn = true),
        ),
        if (list.isAlwaysOn) ...[
          PanelRow(
            icon: AppIcons.hourglass,
            label: t('daily_allowance'),
            detail: list.dailyMinutes == 0
                ? t(list.hasLimits ? 'no_time_limit' : 'no_allowance')
                : t(
                    'used_today',
                    arguments: {'used': '${(usage.seconds / 60).ceil()}', 'total': '${list.dailyMinutes}'},
                  ),
            trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
            onTap: () => _pickLimit(
              list,
              _minuteChoices,
              'minutes_unit',
              list.dailyMinutes,
              (value) => (value, list.dailyOpens),
            ),
          ),
          PanelRow(
            icon: AppIcons.counter,
            label: t('daily_opens'),
            detail: list.dailyOpens == 0
                ? t(list.hasLimits ? 'no_open_limit' : 'no_allowance')
                : t('opened_today', arguments: {'used': '${usage.opens}', 'total': '${list.dailyOpens}'}),
            trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
            onTap: () =>
                _pickLimit(list, _openChoices, 'opens_unit', list.dailyOpens, (value) => (list.dailyMinutes, value)),
          ),
          PanelRow(
            icon: lockIcon(list.lock),
            label: t('lock_mode'),
            detail: lockDetail(list.lock, locks, t) ?? t('lock_${list.lock.name}'),
            trailing: const Icon(AppIcons.choose, size: 18, color: AppColors.hint),
            onTap: () => pickLockMode(
              context,
              current: list.lock,
              // Always on has no end time, so "until time is up" would be forever.
              modes: LockMode.values.where((mode) => mode != LockMode.strict).toList(),
              // Any switch counts as loosening: a "stronger" lock may be the easier
              // one to open, such as a password just made up.
              onPicked: (mode) => _loosen((list) => list.lock = mode),
            ),
          ),
        ],
      ],
    );
  }

  /// [apply] turns a choice into both limits: minutes and opens.
  void _pickLimit(BlockList list, List<int> choices, String unit, int current, (int, int) Function(int) apply) {
    final t = context.read<LanguageProvider>().translate;
    String unlimited(int minutes, int opens) =>
        minutes == 0 && opens == 0 ? 'no_allowance' : (minutes == 0 ? 'no_time_limit' : 'no_open_limit');
    showRowSheet(
      context,
      (sheet) => [
        for (final choice in choices)
          PanelRow(
            label: choice == 0 ? t(unlimited(apply(0).$1, apply(0).$2)) : '$choice ${t(unit)}',
            trailing: choice == current ? const Icon(AppIcons.check, color: AppColors.blue) : null,
            onTap: () {
              Navigator.pop(sheet);
              final (minutes, opens) = apply(choice);
              void change(BlockList list) => list
                ..dailyMinutes = minutes
                ..dailyOpens = opens;
              list.isLoosenedBy(minutes: minutes, opens: opens) ? _loosen(change) : _edit(change);
            },
          ),
      ],
    );
  }

  Widget _presetChip(BlockList list, BlockPreset preset) {
    final isOn = _hasPreset(list, preset);
    return Semantics(
      button: true,
      selected: isOn,
      child: Material(
        color: isOn ? AppColors.red : AppColors.surface,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Without the installed apps only the websites would be added.
          onTap: _apps == null ? null : () => _togglePreset(list, preset),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isOn ? AppIcons.check : AppIcons.add, size: 18, color: isOn ? AppColors.surface : AppColors.blue),
                const SizedBox(width: 6),
                Text(
                  preset.name,
                  style: AppText.detail.copyWith(
                    color: isOn ? AppColors.surface : AppColors.ink,
                    fontWeight: isOn ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sitesPanel(BlockList list) {
    final t = context.watch<LanguageProvider>().translate;
    return Panel(
      children: [
        SwitchRow(
          icon: AppIcons.adult,
          label: t('adult_content'),
          value: list.blocksAdult,
          onToggle: () =>
              list.blocksAdult ? _loosen((list) => list.blocksAdult = false) : _edit((list) => list.blocksAdult = true),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TextField(
            controller: _siteController,
            autocorrect: false,
            keyboardType: TextInputType.url,
            style: AppText.body.copyWith(color: AppColors.ink),
            decoration: InputDecoration(
              hintText: t('add_site_hint'),
              suffixIcon: IconButton(
                icon: const Icon(CupertinoIcons.add_circled_solid, color: AppColors.green, size: 28),
                tooltip: t('add'),
                onPressed: () => _addSite(_siteController.text),
              ),
            ),
            onSubmitted: _addSite,
          ),
        ),
        for (final site in list.sites)
          PanelRow(
            label: site,
            trailing: IconButton(
              icon: const Icon(CupertinoIcons.minus_circle_fill, color: AppColors.red, size: 26),
              tooltip: t('delete'),
              onPressed: () => _loosen((list) => list.sites.remove(site)),
            ),
          ),
      ],
    );
  }
}
