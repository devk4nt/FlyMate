import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/app_config.dart';

class AppleCredential {
  const AppleCredential({
    required this.idToken,
    required this.nonce,
    required this.authorizationCode,
  });

  final String idToken;
  final String nonce;

  /// 계정 삭제 시 Apple 토큰 해지에 사용한다 (5분 내 만료).
  final String authorizationCode;
}

/// 사용자가 로그인 창을 닫음 — 에러로 표시하지 않는다.
class SignInCanceled implements Exception {
  const SignInCanceled();
}

class SignInFailed implements Exception {
  const SignInFailed(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 소셜 로그인 SDK 호출. 서버 세션 교환은 AuthRepository가 담당한다.
class SocialSignIn {
  const SocialSignIn();

  Future<AppleCredential> apple() async {
    final nonce = _randomNonce();
    // iOS는 네이티브, Android는 Services ID를 쓰는 웹 플로우로 인증한다
    final usesWebFlow = !Platform.isIOS;
    if (usesWebFlow &&
        (AppConfig.appleServiceId.isEmpty ||
            AppConfig.appleRedirectUri.isEmpty)) {
      throw const SignInFailed('Apple 로그인이 아직 준비되지 않았습니다. 카카오로 로그인해주세요.');
    }
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: sha256.convert(utf8.encode(nonce)).toString(),
        webAuthenticationOptions: usesWebFlow
            ? WebAuthenticationOptions(
                clientId: AppConfig.appleServiceId,
                redirectUri: Uri.parse(AppConfig.appleRedirectUri),
              )
            : null,
      );
      final idToken = credential.identityToken;
      if (idToken == null) {
        throw const SignInFailed('Apple 인증 정보를 가져올 수 없습니다.');
      }
      return AppleCredential(
        idToken: idToken,
        nonce: nonce,
        authorizationCode: credential.authorizationCode,
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw const SignInCanceled();
      }
      throw SignInFailed(e.message);
    } on SignInWithAppleException {
      throw const SignInFailed('Apple 로그인에 실패했습니다.');
    }
  }

  /// 카카오 액세스 토큰을 반환한다.
  Future<String> kakao() async {
    try {
      if (await isKakaoTalkInstalled()) {
        try {
          return (await UserApi.instance.loginWithKakaoTalk()).accessToken;
        } catch (e) {
          if (_isCanceled(e)) rethrow;
          // 카카오톡은 있지만 로그인 계정이 없는 경우 등은 계정 로그인으로 이어간다
        }
      }
      return (await UserApi.instance.loginWithKakaoAccount()).accessToken;
    } catch (e) {
      if (_isCanceled(e)) throw const SignInCanceled();
      throw const SignInFailed('카카오 로그인에 실패했습니다.');
    }
  }

  static bool _isCanceled(Object error) => switch (error) {
    PlatformException(:final code) => code == 'CANCELED',
    KakaoClientException(:final reason) => reason == ClientErrorCause.cancelled,
    KakaoAuthException(:final error) => error == AuthErrorCause.accessDenied,
    _ => false,
  };

  static String _randomNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return [
      for (var i = 0; i < length; i++) charset[random.nextInt(charset.length)],
    ].join();
  }
}
