import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// 当前正在播放的曲目信息（给底部迷你播放条用）。
class NowPlaying {
  const NowPlaying({
    required this.path,
    required this.title,
    required this.genre,
    this.trackId,
  });

  final String path;
  final String title;
  final String genre;
  final int? trackId;
}

/// 播放器封装（全局单例）。
///
/// 全 App 只留一个 AudioPlayer，避免"详情页播着、列表页又播一个"的重叠问题。
/// 另外维护一个 [current]，让底部迷你播放条随时知道现在在放什么——
/// 这是音乐类 App 的基本体验：切到任何页面，正在放的东西都还在手边。
class PlayerService {
  PlayerService._();
  static final PlayerService instance = PlayerService._();

  final AudioPlayer _player = AudioPlayer();
  String? _currentPath;

  /// 当前播放内容，null 表示没在放
  final ValueNotifier<NowPlaying?> current = ValueNotifier<NowPlaying?>(null);

  AudioPlayer get player => _player;
  String? get currentPath => _currentPath;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<PlayerState> get stateStream => _player.playerStateStream;
  Duration? get duration => _player.duration;
  bool get playing => _player.playing;

  Future<void> playFile(
    String path, {
    String? title,
    String? genre,
    int? trackId,
  }) async {
    if (_currentPath != path) {
      _currentPath = path;
      await _player.setFilePath(path);
    }
    current.value = NowPlaying(
      path: path,
      title: title ?? current.value?.title ?? path.split(RegExp(r'[\\/]')).last,
      genre: genre ?? current.value?.genre ?? '',
      trackId: trackId ?? current.value?.trackId,
    );
    await _player.play();
  }

  Future<void> pause() => _player.pause();

  Future<void> toggle(
    String path, {
    String? title,
    String? genre,
    int? trackId,
  }) async {
    if (_currentPath != path) {
      await playFile(path, title: title, genre: genre, trackId: trackId);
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
    current.value = null;
  }

  Future<void> setLoop(bool on) =>
      _player.setLoopMode(on ? LoopMode.one : LoopMode.off);

  Future<void> dispose() => _player.dispose();
}
