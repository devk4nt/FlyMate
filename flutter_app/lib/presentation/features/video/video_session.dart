import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/video_cache.dart';

/// 영상 한 편의 재생 세션.
///
/// 캐시에 내려받은 뒤 플레이어를 붙이고, 백그라운드로 가면 멈춘다.
/// 위젯과 수명이 같으므로 Bloc이 아니라 화면이 직접 소유한다.
class VideoSession extends ChangeNotifier with WidgetsBindingObserver {
  VideoSession({
    required this._url,
    required this._cache,
    this._fallbackDuration = Duration.zero,
  }) {
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
  }

  final Uri _url;
  final VideoCache _cache;
  final Duration _fallbackDuration;

  VideoPlayerController? _controller;
  var _isDisposed = false;
  var _shouldPlay = false;
  var _isMuted = false;
  var _hasError = false;
  Duration? _pendingSeek;

  VideoPlayerController? get controller => _controller;
  bool get hasError => _hasError;
  bool get isMuted => _isMuted;

  /// 아직 내려받는 중이어도 재생하기로 했으면 true
  bool get isPlaying => _shouldPlay;
  bool get isLoading => _controller == null && !_hasError;
  Duration get position =>
      _pendingSeek ?? _controller?.value.position ?? Duration.zero;
  Duration get duration => _controller?.value.duration ?? _fallbackDuration;

  Future<void> load() async {
    _hasError = false;
    final uri = await _cache.localUri(_url);
    if (_isDisposed) return;
    final controller = uri.isScheme('file')
        ? VideoPlayerController.file(File.fromUri(uri))
        : VideoPlayerController.networkUrl(uri);
    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      if (_isDisposed) return;
      _hasError = true;
      notifyListeners();
      return;
    }
    if (_isDisposed) {
      await controller.dispose();
      return;
    }
    _controller = controller..addListener(_onPlayerChanged);
    // 내려받는 동안 들어온 요청을 여기서 반영한다
    await controller.setVolume(_isMuted ? 0 : 1);
    if (_pendingSeek case final target?) {
      await controller.seekTo(target);
      _pendingSeek = null;
    }
    if (_shouldPlay) await controller.play();
    if (!_isDisposed) notifyListeners();
  }

  void _onPlayerChanged() {
    if (_controller?.value.isCompleted ?? false) {
      // 끝나면 처음으로 되돌려 다시 탭했을 때 바로 재생되게 한다
      _shouldPlay = false;
      _keepAwake(false);
      return seekTo(Duration.zero);
    }
    notifyListeners();
  }

  /// 재생하는 동안 화면이 꺼지지 않게 한다.
  void _keepAwake(bool enable) =>
      unawaited(WakelockPlus.toggle(enable: enable).catchError((Object _) {}));

  void play() {
    _shouldPlay = true;
    _keepAwake(true);
    unawaited(_controller?.play());
    notifyListeners();
  }

  void pause() {
    _shouldPlay = false;
    _keepAwake(false);
    unawaited(_controller?.pause());
    notifyListeners();
  }

  void togglePlay() => _shouldPlay ? pause() : play();

  /// 이동이 끝나기 전에는 이전 위치 대신 [target]을 현재 위치로 알린다.
  void seekTo(Duration target) {
    _pendingSeek = target;
    if (_controller case final controller?) {
      unawaited(
        controller.seekTo(target).whenComplete(() {
          // 그 사이 다른 곳으로 옮겼으면 마지막 이동이 끝나기를 기다린다
          if (_pendingSeek == target) _pendingSeek = null;
        }),
      );
    }
    notifyListeners();
  }

  void playFrom(Duration target) {
    seekTo(target);
    play();
  }

  void toggleMute() {
    _isMuted = !_isMuted;
    unawaited(_controller?.setVolume(_isMuted ? 0 : 1));
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) pause();
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (_shouldPlay) _keepAwake(false);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller?.dispose());
    super.dispose();
  }
}
