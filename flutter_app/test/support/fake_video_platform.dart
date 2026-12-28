import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// 테스트 시간에 맞춰 재생 위치가 흐르는 영상 한 편
class FakeVideoPlatform extends VideoPlayerPlatform {
  FakeVideoPlatform({
    this.duration = const Duration(seconds: 83),
    this.size = const Size(720, 1280),
    this.frame = const SizedBox.expand(),
  });

  final Duration duration;
  final Size size;
  final Widget frame;

  static const _tick = Duration(milliseconds: 100);

  var position = Duration.zero;
  var isPlaying = false;
  Timer? _timer;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: duration,
      size: size,
    ),
  );

  @override
  Future<void> play(int playerId) async {
    isPlaying = true;
    _timer ??= Timer.periodic(_tick, (_) => position += _tick);
  }

  @override
  Future<void> pause(int playerId) async => _stop();

  @override
  Future<void> dispose(int playerId) async => _stop();

  void _stop() {
    isPlaying = false;
    _timer?.cancel();
    _timer = null;
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      this.position = position;

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool preventsDisplaySleepDuringVideoPlayback,
  ) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => frame;
}
