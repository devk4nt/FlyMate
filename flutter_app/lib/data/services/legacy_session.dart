import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 네이티브 iOS 앱(1.x)이 키체인에 남긴 로그인 세션을 이어받는다.
///
/// 저장 위치가 달라 그대로 두면 업데이트한 모든 사용자가 로그아웃된다.
Future<void> restoreLegacySession(
  SupabaseClient client, {
  required String supabaseUrl,
  bool? isIOS,
}) async {
  if (!(isIOS ?? Platform.isIOS) || client.auth.currentSession != null) return;
  const channel = MethodChannel('com.flymate.app/legacy_session');
  // supabase-swift의 기본 저장 키
  final key = 'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token';
  try {
    final token = await channel.invokeMethod<String>('refreshToken', key);
    if (token == null) return;
    await client.auth.setSession(token).timeout(const Duration(seconds: 5));
    await channel.invokeMethod<void>('clear', key);
  } on AuthApiException catch (e) {
    // 만료되었거나 이미 쓴 토큰 — 다시 시도해도 같으므로 지우고 로그인 화면으로 보낸다
    debugPrint('기존 세션이 만료됨: $e');
    await channel.invokeMethod<void>('clear', key);
  } catch (e) {
    // 오프라인이면 남겨 두고 다음 실행에서 다시 시도한다
    debugPrint('기존 세션 복원 실패: $e');
  }
}
