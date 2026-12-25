import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../domain/entities/user.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../supabase_support.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._client, this._preferences);

  final SupabaseClient _client;
  final SharedPreferencesAsync _preferences;

  static const _cachedUserKey = 'auth.lastKnownUserRow';

  @override
  Future<User?> currentUser() async {
    // 로컬 세션 유무로만 판단한다 — 오프라인이라고 로그인 화면으로 보내지 않기 위해서다.
    final session = _client.auth.currentSession;
    if (session == null) return null;
    final cached = await _cachedUser();
    if (cached != null && cached.id == session.user.id) return cached;
    return guarded(() => _fetchUser(session.user.id));
  }

  Future<User> _fetchUser(String id) async {
    final row = await _client.from(Tables.users).select().eq('id', id).single();
    await _preferences.setString(_cachedUserKey, jsonEncode(row));
    return Mappers.user(row);
  }

  Future<User?> _cachedUser() async {
    try {
      final raw = await _preferences.getString(_cachedUserKey);
      return raw == null ? null : Mappers.user(jsonDecode(raw) as Json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<User> signInWithApple({
    required String idToken,
    required String nonce,
  }) => guarded(() async {
    final response = await _client.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: nonce,
    );
    return _fetchUser(response.user!.id);
  });

  @override
  Future<User> signInWithKakao(String accessToken) => guarded(() async {
    // 카카오는 Edge Function으로 Supabase 세션을 발급받는다
    final response = await _client.functions.invoke(
      'kakao-sign-in',
      body: {'access_token': accessToken},
    );
    final data = response.data as Json;
    final auth = await _client.auth.setSession(
      data['refresh_token'] as String,
      accessToken: data['access_token'] as String,
    );
    return _fetchUser(auth.user!.id);
  });

  @override
  Future<User> signInWithEmail({
    required String email,
    required String password,
  }) => guarded(() async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    return _fetchUser(response.user!.id);
  });

  @override
  Future<void> signOut() => guarded(_client.auth.signOut);

  @override
  Future<void> deleteAccount({String? appleAuthorizationCode}) =>
      guarded(() async {
        await _client.functions.invoke(
          'delete-account',
          body: {
            'apple_authorization_code': ?appleAuthorizationCode,
            // 웹 플로우 코드는 Services ID로 발급되어 서버가 다르게 교환해야 한다
            if (appleAuthorizationCode != null && !Platform.isIOS)
              'apple_web_flow': true,
          },
        );
        // 서버에서 계정이 이미 사라졌으므로 로컬 세션만 정리한다
        await _client.auth.signOut(scope: SignOutScope.local);
      });

  @override
  Stream<User?> observeAuthState() async* {
    final states = _client.auth.onAuthStateChange.handleError((Object e) {
      // 토큰 갱신 실패(오프라인)는 로그아웃이 아니다 — SDK가 재연결 시 다시 시도한다
      debugPrint('인증 상태 스트림 오류: $e');
    });
    await for (final AuthState(:event, :session) in states) {
      switch (event) {
        case AuthChangeEvent.initialSession ||
            AuthChangeEvent.signedIn ||
            AuthChangeEvent.tokenRefreshed:
          if (session == null) continue;
          try {
            yield await _fetchUser(session.user.id);
          } catch (e) {
            // 조회 실패를 null로 내보내면 로그인이 로그아웃으로 뒤집힌다 — 성공할 때만 전달
            debugPrint('프로필 조회 실패: $e');
          }
        case AuthChangeEvent.signedOut:
          await _preferences.remove(_cachedUserKey);
          yield null;
        default:
          break;
      }
    }
  }
}
