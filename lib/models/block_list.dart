import 'dart:convert';
import 'block_presets.dart';
import 'lock_mode.dart';

/// Apps and websites blocked together.
class BlockList {
  final String id;
  String name;
  List<String> apps;

  /// Rules as returned by `normalizeSite`.
  List<String> sites;
  bool blocksAdult;

  /// Blocks around the clock, without a session or schedule.
  bool isAlwaysOn;

  /// While always on: what it takes to loosen this list.
  LockMode lock;

  /// While always on: how long and how often per day the list stays usable.
  /// 0 = no limit of that kind; with both 0 it is never usable.
  int dailyMinutes;
  int dailyOpens;

  BlockList({
    required this.id,
    required this.name,
    List<String>? apps,
    List<String>? sites,
    this.blocksAdult = false,
    this.isAlwaysOn = false,
    this.lock = LockMode.none,
    this.dailyMinutes = 0,
    this.dailyOpens = 0,
  })  : apps = apps ?? [],
        sites = sites ?? [];

  bool get hasLimits => dailyMinutes > 0 || dailyOpens > 0;

  /// Whether these limits would allow more use in some way than the current ones.
  bool isLoosenedBy({required int minutes, required int opens}) {
    if (minutes == 0 && opens == 0) return false;
    if (!hasLimits) return true;
    bool allowsMore(int value, int current) => current != 0 && (value == 0 || value > current);
    return allowsMore(minutes, dailyMinutes) || allowsMore(opens, dailyOpens);
  }

  /// [sites] plus everything the adult switch stands for.
  List<String> get effectiveSites => [...sites, if (blocksAdult) ...adultSites];

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'apps': apps,
        'sites': sites,
        'blocksAdult': blocksAdult,
        'isAlwaysOn': isAlwaysOn,
        'lock': lock.name,
        'dailyMinutes': dailyMinutes,
        'dailyOpens': dailyOpens,
      };

  factory BlockList.fromMap(Map<String, dynamic> map) => BlockList(
        id: map['id'] ?? '',
        name: map['name'] ?? '',
        apps: List<String>.from(map['apps'] ?? const []),
        sites: List<String>.from(map['sites'] ?? const []),
        blocksAdult: map['blocksAdult'] ?? false,
        isAlwaysOn: map['isAlwaysOn'] ?? false,
        lock: LockMode.parse(map['lock']),
        dailyMinutes: map['dailyMinutes'] ?? 0,
        dailyOpens: map['dailyOpens'] ?? 0,
      );

  String toJson() => json.encode(toMap());

  factory BlockList.fromJson(String source) => BlockList.fromMap(json.decode(source));
}
