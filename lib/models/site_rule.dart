/// Turns user input into a site rule, or null when nothing usable is left.
///
/// With a dot it is an address: `https://www.X.com/` becomes `x.com`, which covers
/// subdomains; a path narrows it (`youtube.com/shorts`). Without a dot it is a
/// keyword matched anywhere in the address.
String? normalizeSite(String input) {
  var site = input.trim().toLowerCase();
  site = site.replaceFirst(RegExp(r'^[a-z][a-z0-9+.-]*://'), '');
  site = site.replaceFirst(RegExp(r'^(www|m|mobile)\.(?=[^/]*\.)'), '');
  site = site.replaceFirst(RegExp(r'[?#].*$'), '');
  site = site.replaceFirst(RegExp(r'/+$'), '');
  if (site.contains(RegExp(r'\s'))) return null;
  // One or two letters would match nearly every address.
  if (!site.contains('.') && site.runes.length < 3) return null;
  return site.isEmpty ? null : site;
}
