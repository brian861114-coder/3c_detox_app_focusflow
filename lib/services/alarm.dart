import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// The looping end-of-session alarm. Silences itself after [autoStopAfter].
class Alarm {
  static const autoStopAfter = Duration(minutes: 5);

  final VoidCallback onChanged;
  final AudioPlayer _player = AudioPlayer();
  Timer? _autoStopTimer;
  bool _isRinging = false;

  Alarm({required this.onChanged});

  bool get isRinging => _isRinging;

  Future<void> ring() async {
    _isRinging = true;
    _autoStopTimer?.cancel();
    _autoStopTimer = Timer(autoStopAfter, stop);
    onChanged();
    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('retro_alarm.wav'));
    } catch (e) {
      debugPrint('Alarm error: $e');
    }
  }

  void stop() {
    if (!_isRinging) return;
    _isRinging = false;
    _autoStopTimer?.cancel();
    _player.stop();
    onChanged();
  }

  void dispose() {
    _autoStopTimer?.cancel();
    _player.dispose();
  }
}
