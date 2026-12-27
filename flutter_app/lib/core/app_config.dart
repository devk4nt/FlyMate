/// 빌드 시 `--dart-define-from-file=config/<환경>.json`으로 주입하는 설정.
/// 값은 저장소에 커밋하지 않는다 — `config/example.json`을 복사해 채운다.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const kakaoAppKey = String.fromEnvironment('KAKAO_APP_KEY');

  /// Android의 Sign in with Apple(웹 플로우)에 쓰는 Services ID와 리다이렉트 주소
  static const appleServiceId = String.fromEnvironment('APPLE_SERVICE_ID');
  static const appleRedirectUri = String.fromEnvironment('APPLE_REDIRECT_URI');

  /// staging 빌드에만 존재한다. 비어 있으면 테스트 계정 로그인이 비활성화된다.
  static const stagingTestPassword = String.fromEnvironment(
    'STAGING_TEST_PASSWORD',
  );

  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
