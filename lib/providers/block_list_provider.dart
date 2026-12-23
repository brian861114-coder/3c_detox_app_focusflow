import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import '../models/block_list.dart';

/// Messages, maps, camera and payment, as preinstalled on Samsung and Google phones.
const _defaultAllowedApps = [
  'com.samsung.android.messaging',
  'com.google.android.apps.messaging',
  'jp.naver.line.android',
  'com.google.android.apps.maps',
  'com.sec.android.app.camera',
  'com.samsung.android.spay',
  'com.google.android.apps.walletnfcrel',
];

/// Owns the block lists, which one manual sessions use, and the apps that stay
/// usable while the whole phone is locked.
class BlockListProvider with ChangeNotifier {
  List<BlockList> _lists = [];
  String _activeId = '';
  bool _isLocked = false;
  Set<String> _allowedApps = {..._defaultAllowedApps};

  /// Completes once the stored lists are available.
  late final Future<void> ready = _load();

  BlockListProvider() {
    ready;
  }

  List<BlockList> get lists => List.unmodifiable(_lists);
  String get activeId => _activeId;

  /// While a session runs, lists cannot be deleted and the active one cannot change.
  bool get isLocked => _isLocked;
  set isLocked(bool value) {
    if (_isLocked == value) return;
    _isLocked = value;
    notifyListeners();
  }

  Set<String> get allowedApps => _allowedApps;

  bool get canDelete => _lists.length > 1 && !_isLocked;

  /// Reads everything again, after a backup was restored.
  Future<void> reload() => _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList('blockLists') ?? const [];
    _lists = stored.isNotEmpty
        ? stored.map(BlockList.fromJson).toList()
        // First launch, or upgrade from the single pre-list blacklist.
        : [_newList(systemLanguageCode(), apps: prefs.getStringList('blacklistedApps'))];

    final activeId = prefs.getString('activeBlockListId');
    _activeId = find(activeId)?.id ?? _lists.first.id;
    _allowedApps = {...prefs.getStringList('allowedApps') ?? _defaultAllowedApps};
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('allowedApps', _allowedApps.toList());
    await prefs.setStringList('blockLists', _lists.map((e) => e.toJson()).toList());
    await prefs.setString('activeBlockListId', _activeId);
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  BlockList _newList(String languageCode, {List<String>? apps}) {
    final baseName = appStrings[languageCode]!['new_list_name']!;
    var counter = 1;
    while (_lists.any((list) => list.name == '$baseName$counter')) {
      counter++;
    }
    return BlockList(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: '$baseName$counter',
      apps: apps,
    );
  }

  void toggleAllowed(String packageName) {
    if (!_allowedApps.remove(packageName)) _allowedApps.add(packageName);
    _changed();
  }

  BlockList? find(String? id) {
    for (final list in _lists) {
      if (list.id == id) return list;
    }
    return null;
  }

  /// List [id], falling back to the active list when [id] is null or gone.
  BlockList? resolve(String? id) => find(id) ?? find(_activeId);

  void setActive(String id) {
    if (_isLocked) return;
    _activeId = id;
    _changed();
  }

  /// Creates an empty list with an unused default name and returns its id.
  String create({required String languageCode}) {
    final list = _newList(languageCode);
    _lists.add(list);
    _changed();
    return list.id;
  }

  /// Ignored when [name] is empty or taken by another list.
  void rename(String id, String name) {
    final list = find(id);
    if (list == null || name.isEmpty || _lists.any((l) => l.name == name && l.id != id)) return;
    list.name = name;
    _changed();
  }

  /// Returns false when the list cannot be deleted (last list, or a session is running).
  bool delete(String id) {
    if (!canDelete) return false;
    _lists.removeWhere((list) => list.id == id);
    if (_activeId == id) _activeId = _lists.first.id;
    _changed();
    return true;
  }

  /// Applies [change] to list [id], then saves.
  void edit(String id, void Function(BlockList) change) {
    final list = find(id);
    if (list == null) return;
    change(list);
    _changed();
  }
}
