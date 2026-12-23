import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _audioExtensions = ['.mp3', '.wav', '.m4a', '.aac', '.flac'];

/// File name of a music path, for display.
String trackName(String path) => path.split(RegExp(r'[/\\]')).last;

/// Background music: the playlist, its settings and playback during a session.
class MusicProvider with ChangeNotifier {
  final AudioPlayer _player = AudioPlayer();
  late final StreamSubscription<void> _completeSubscription;

  bool _isEnabled = false;
  bool _isShuffle = false;
  List<String> _paths = [];
  int _currentIndex = 0;
  bool _sessionActive = false;

  /// Completes once the stored playlist is available.
  late final Future<void> ready = _load();

  MusicProvider() {
    _completeSubscription = _player.onPlayerComplete.listen((_) {
      if (_sessionActive && _isEnabled) _playNext();
    });
    ready;
  }

  bool get isEnabled => _isEnabled;
  bool get isShuffle => _isShuffle;
  List<String> get paths => List.unmodifiable(_paths);
  int get currentIndex => _currentIndex;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _isEnabled = prefs.getBool('isMusicEnabled') ?? false;
    _isShuffle = prefs.getBool('isShuffleMusic') ?? false;
    _paths = prefs.getStringList('musicPaths') ?? [];
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isMusicEnabled', _isEnabled);
    await prefs.setBool('isShuffleMusic', _isShuffle);
    await prefs.setStringList('musicPaths', _paths);
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  // --- Session hooks, called by FocusProvider ---

  /// [play] is false when a session is restored after an app restart.
  void onSessionStarted({bool play = true}) {
    _sessionActive = true;
    if (play && _isEnabled) _playFromStart();
  }

  void onSessionEnded() {
    _sessionActive = false;
    _player.stop();
  }

  // --- Settings and playlist ---

  void toggleEnabled() {
    _isEnabled = !_isEnabled;
    if (!_isEnabled) {
      _player.stop();
    } else if (_sessionActive) {
      _playFromStart();
    }
    _changed();
  }

  void toggleShuffle() {
    _isShuffle = !_isShuffle;
    _changed();
  }

  void addPaths(Iterable<String> paths) {
    for (final path in paths) {
      if (!_paths.contains(path)) _paths.add(path);
    }
    _changed();
  }

  Future<void> addFromDirectory(String directoryPath) async {
    try {
      final directory = Directory(directoryPath);
      if (!await directory.exists()) return;
      final found = <String>[];
      await for (final entity in directory.list(recursive: true, followLinks: false)) {
        if (entity is File && _audioExtensions.any(entity.path.toLowerCase().endsWith)) {
          found.add(entity.path);
        }
      }
      addPaths(found);
    } catch (e) {
      debugPrint('Error reading directory: $e');
    }
  }

  void removePath(String path) {
    final index = _paths.indexOf(path);
    if (index == -1) return;
    _paths.removeAt(index);
    if (index < _currentIndex) {
      _currentIndex--;
    } else if (index == _currentIndex && _sessionActive && _isEnabled) {
      // The playing track was removed: move on to what now sits at this index.
      _player.stop();
      if (_paths.isNotEmpty) {
        _currentIndex %= _paths.length;
        _playCurrent();
      }
    }
    if (_currentIndex >= _paths.length) _currentIndex = 0;
    _changed();
  }

  void clear() {
    _paths = [];
    _currentIndex = 0;
    _player.stop();
    _changed();
  }

  /// Plays one chosen track; this turns shuffle off and music on.
  Future<void> playTrack(int index) async {
    if (index < 0 || index >= _paths.length) return;
    _currentIndex = index;
    _isShuffle = false;
    _isEnabled = true;
    _save();
    await _player.stop();
    _playCurrent();
    notifyListeners();
  }

  // --- Playback ---

  void _playFromStart() {
    if (_paths.isEmpty) return;
    _currentIndex = _isShuffle ? Random().nextInt(_paths.length) : 0;
    _playCurrent();
  }

  void _playNext() {
    if (_paths.isEmpty) return;
    _currentIndex = _isShuffle ? Random().nextInt(_paths.length) : (_currentIndex + 1) % _paths.length;
    _playCurrent();
  }

  Future<void> _playCurrent() async {
    // Each failure removes one path, so this loop terminates.
    while (_paths.isNotEmpty) {
      if (_currentIndex >= _paths.length) _currentIndex = 0;
      final path = _paths[_currentIndex];
      try {
        if (!await File(path).exists()) throw Exception('File not found');
        await _player.play(DeviceFileSource(path));
        return;
      } catch (e) {
        debugPrint('Error playing music: $e');
        _paths.remove(path);
        _save();
      }
    }
    _isEnabled = false;
    _changed();
  }

  @override
  void dispose() {
    _completeSubscription.cancel();
    _player.dispose();
    super.dispose();
  }
}
