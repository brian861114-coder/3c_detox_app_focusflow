class InstalledApp {
  final String name;
  final String packageName;

  const InstalledApp({required this.name, required this.packageName});

  bool matches(String query) {
    final q = query.toLowerCase();
    return name.toLowerCase().contains(q) || packageName.toLowerCase().contains(q);
  }
}
