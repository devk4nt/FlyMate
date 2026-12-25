import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/repositories/repositories.dart';
import 'notifications_service.dart';

/// 이 기기의 FCM 토큰을 로그인한 사용자에게 연결한다.
class PushRegistration {
  PushRegistration(this._push, this._users);

  final PushService _push;
  final UserRepository _users;

  StreamSubscription<String>? _refreshes;
  String? _token;

  /// 권한을 요청하고 토큰을 등록한다. 여러 번 불러도 된다.
  Future<void> requestPermissionAndRegister() async {
    await _push.requestPermission();
    await register();
  }

  /// 권한이 거부된 상태도 `notificationsEnabled: false`로 서버에 알린다.
  Future<void> register() async {
    try {
      await _refreshes?.cancel();
      _refreshes = _push.tokenRefreshes.listen(_save);
      if (await _push.token() case final token?) await _save(token);
    } catch (e) {
      debugPrint('푸시 등록 실패: $e');
    }
  }

  Future<void> _save(String token) async {
    _token = token;
    try {
      await _users.registerDeviceToken(
        token,
        notificationsEnabled: await _push.isPermissionGranted(),
      );
    } catch (e) {
      debugPrint('FCM 토큰 저장 실패: $e');
    }
  }

  /// 로그아웃 **전에** 불러야 한다 — 세션이 끊기면 서버가 삭제를 거부한다.
  Future<void> unregister() async {
    await _refreshes?.cancel();
    _refreshes = null;
    final token = _token;
    _token = null;
    if (token == null) return;
    try {
      await _users.removeDeviceToken(token);
    } catch (e) {
      debugPrint('FCM 토큰 삭제 실패: $e');
    }
  }
}
