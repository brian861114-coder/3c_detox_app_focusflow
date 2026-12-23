import 'package:flutter/foundation.dart';
import 'native_bridge.dart';

/// The time blocking goes by. While something is locked, Android's BlockClock
/// ignores changes to the phone's clock; this follows it between readings with a
/// stopwatch, which changing the clock does not affect.
abstract final class AppClock {
  static final _sinceReading = Stopwatch();
  static int? _millis;

  /// Whether the phone's clock was changed while something is locked.
  static final isTampered = ValueNotifier(false);

  static DateTime now() {
    final millis = _millis;
    return millis == null
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(millis + _sinceReading.elapsedMilliseconds);
  }

  static Future<void> sync() async {
    final reading = await NativeBridge.getClock();
    if (reading == null) return;
    _millis = reading.millis;
    _sinceReading
      ..reset()
      ..start();
    isTampered.value = reading.isTampered;
  }

  @visibleForTesting
  static void reset() {
    _millis = null;
    isTampered.value = false;
  }
}
