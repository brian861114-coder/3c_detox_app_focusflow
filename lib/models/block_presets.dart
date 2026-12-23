import 'installed_app.dart';

/// A service that can be blocked in one tap: its addresses plus any installed
/// app whose name or package matches [appPattern].
class BlockPreset {
  final String name;
  final List<String> sites;
  final String appPattern;

  const BlockPreset(this.name, this.sites, this.appPattern);

  Iterable<String> packagesIn(Iterable<InstalledApp> apps) {
    final pattern = RegExp(appPattern, caseSensitive: false);
    return apps
        .where((app) => pattern.hasMatch(app.name) || pattern.hasMatch(app.packageName))
        .map((app) => app.packageName);
  }
}

const blockPresets = [
  BlockPreset('X', ['x.com', 'twitter.com', 't.co'], r'^com\.twitter\.android|^X$'),
  BlockPreset('PTT', ['ptt.cc', 'pttweb.cc', 'moptt.tw', 'disp.cc'], r'ptt|pitt\b'),
  BlockPreset('NGA', ['nga.cn', 'ngabbs.com', 'nga.178.com'], r'\bNGA\b|androidnga'),
  BlockPreset('巴哈姆特', ['gamer.com.tw'], r'巴哈|^tw\.com\.gamer\.'),
  BlockPreset('Dcard', ['dcard.tw'], r'dcard'),
  BlockPreset('Reddit', ['reddit.com', 'redd.it'], r'reddit'),
  BlockPreset('Threads', ['threads.net', 'threads.com'], r'^com\.instagram\.barcelona'),
  BlockPreset('Instagram', ['instagram.com'], r'^com\.instagram\.android'),
  BlockPreset('Facebook', ['facebook.com', 'fb.com'], r'^com\.facebook\.(katana|lite)'),
  BlockPreset('YouTube', ['youtube.com', 'youtu.be'], r'^com\.google\.android\.youtube'),
  BlockPreset('TikTok', ['tiktok.com'], r'tiktok|^com\.zhiliaoapp|^com\.ss\.android\.ugc'),
];

/// Address keywords for the "adult websites" switch. Kept long and specific so
/// ordinary addresses do not match.
const adultSites = [
  'porn', 'xvideos', 'xnxx', 'xhamster', 'redtube', 'spankbang', 'eporner', 'tube8', 'beeg.com',
  'hentai', 'hanime', 'rule34', 'gelbooru', 'danbooru', 'nozomi.la', 'hitomi.la', '18comic', 'wnacg',
  'missav', 'jable.tv', 'avgle', '85tube', 'javdb', 'javbus', 'javlibrary', 'supjav', 'thisav', 'netflav',
  'njav', '91porn', 't66y.com', 'sehuatang', 'chaturbate', 'stripchat', 'livejasmin', 'bongacams',
  'onlyfans', 'fansly', 'fc2ppv', 'dmm.co.jp', 'dlsite.com/maniax', 'motherless', 'brazzers', 'erome.com',
  'nsfw', 'sexvid', 'sextube', 'xxxvideo',
];
