import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// 播放器封装（全局单例）。
///
/// 全 App 只留一个 AudioPlayer，避免"详情页播着、列表页又播一个"的重叠问题。
class PlayerService {
  PlayerService._();
  static final PlayerService instance = PlayerService._();

  final AudioPlayer _player = AudioPlayer();
  String? _currentPath;

  AudioPlayer get player => _player;
  String? get currentPath => _currentPath;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<PlayerState> get stateStream => _player.playerStateStream;
  Duration? get duration => _player.duration;

  /// 播放某个本地文件。如果就是当前这个，直接续播，不重载。
  Future<void> playFile(String path) async {
    if (_currentPath == path) {
      await _player.play();
      return;
    }
    _currentPath = path;
    await _player.setFilePath(path);
    await _player.play();
  }

  Future<void> pause() => _player.pause();

  Future<void> toggle(String path) async {
    if (_currentPath != path) {
      await playFile(path);
      return;
    }
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> seek(Duration d) => _player.seek(d);

  Future<void> stop() async {
    await _player.stop();
    _currentPath = null;
  }

  /// 单曲循环开关（听辨时常用，方便反复听同一段）
  Future<void> setLoop(bool on) =>
      _player.setLoopMode(on ? LoopMode.one : LoopMode.off);

  Future<void> dispose() => _player.dispose();
}
