/// How a running block may be ended early, from weakest to strongest.
enum LockMode {
  /// Any time.
  none,

  /// After a waiting period.
  delay,

  /// After typing a random string.
  randomText,

  /// With the unlock password.
  password,

  /// Not at all: only when the time is up.
  strict;

  static LockMode parse(Object? name, {LockMode fallback = LockMode.none}) =>
      LockMode.values.asNameMap()[name] ?? fallback;

  static LockMode strongest(Iterable<LockMode> modes) =>
      modes.fold(LockMode.none, (a, b) => a.index >= b.index ? a : b);
}
