import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_config.dart';
import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/repositories/repositories.dart';
import '../../services/analytics.dart';
import '../../services/social_sign_in.dart';

/// `scripts/seed-staging.mjs`가 만드는 스테이징 테스트 계정
enum StagingAccount {
  owner('test@flymate.app', '방장 (김하늘)'),
  member('test2@flymate.app', '멤버 (이수민)'),
  applicant('test3@flymate.app', '신청자 (박지원)');

  const StagingAccount(this.email, this.title);
  final String email;
  final String title;
}

/// 로고를 여러 번 탭했을 때 열리는 숨은 로그인 수단
enum HiddenLogin { none, email, stagingAccounts }

sealed class LoginEvent extends Equatable {
  const LoginEvent();

  @override
  List<Object?> get props => const [];
}

final class AppleLoginRequested extends LoginEvent {
  const AppleLoginRequested();
}

final class KakaoLoginRequested extends LoginEvent {
  const KakaoLoginRequested();
}

final class EmailLoginSubmitted extends LoginEvent {
  const EmailLoginSubmitted({required this.email, required this.password});
  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];
}

final class StagingAccountSelected extends LoginEvent {
  const StagingAccountSelected(this.account);
  final StagingAccount account;

  @override
  List<Object?> get props => [account];
}

final class LogoTapped extends LoginEvent {
  const LogoTapped();
}

final class HiddenLoginDismissed extends LoginEvent {
  const HiddenLoginDismissed();
}

final class LoginErrorDismissed extends LoginEvent {
  const LoginErrorDismissed();
}

class LoginState extends Equatable {
  const LoginState({
    this.isLoading = false,
    this.error,
    this.logoTapCount = 0,
    this.hiddenLogin = HiddenLogin.none,
    this.user,
  });

  final bool isLoading;
  final AppError? error;
  final int logoTapCount;
  final HiddenLogin hiddenLogin;

  /// 로그인에 성공한 사용자 — AppBloc이 받아 화면을 전환한다.
  final User? user;

  LoginState copyWith({
    bool? isLoading,
    AppError? Function()? error,
    int? logoTapCount,
    HiddenLogin? hiddenLogin,
    User? user,
  }) => LoginState(
    isLoading: isLoading ?? this.isLoading,
    error: error == null ? this.error : error(),
    logoTapCount: logoTapCount ?? this.logoTapCount,
    hiddenLogin: hiddenLogin ?? this.hiddenLogin,
    user: user ?? this.user,
  );

  @override
  List<Object?> get props => [
    isLoading,
    error,
    logoTapCount,
    hiddenLogin,
    user,
  ];
}

class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc({
    required this._auth,
    required this._socialSignIn,
    required this._analytics,
    this._stagingTestPassword = AppConfig.stagingTestPassword,
    this._now = DateTime.now,
  }) : super(const LoginState()) {
    on<AppleLoginRequested>(
      (_, emit) => _login(emit, 'apple', () async {
        final credential = await _socialSignIn.apple();
        return _auth.signInWithApple(
          idToken: credential.idToken,
          nonce: credential.nonce,
        );
      }),
    );
    on<KakaoLoginRequested>(
      (_, emit) => _login(
        emit,
        'kakao',
        () async => _auth.signInWithKakao(await _socialSignIn.kakao()),
      ),
    );
    on<EmailLoginSubmitted>(_onEmailLoginSubmitted);
    on<StagingAccountSelected>((event, emit) async {
      if (_stagingTestPassword.isEmpty) return;
      emit(state.copyWith(hiddenLogin: HiddenLogin.none));
      await _login(
        emit,
        'email',
        () => _auth.signInWithEmail(
          email: event.account.email,
          password: _stagingTestPassword,
        ),
      );
    });
    on<LogoTapped>(_onLogoTapped);
    on<HiddenLoginDismissed>(
      (_, emit) => emit(state.copyWith(hiddenLogin: HiddenLogin.none)),
    );
    on<LoginErrorDismissed>(
      (_, emit) => emit(state.copyWith(error: () => null)),
    );
  }

  /// 이메일 로그인 시트를 여는 로고 탭 횟수 (스토어 심사용)
  static const emailLoginTapThreshold = 5;

  /// 테스트 계정 선택을 여는 로고 탭 횟수 — staging 빌드에서만 동작
  static const stagingLoginTapThreshold = 2;

  /// 서버 가입 처리와 첫 로그인 사이의 허용 오차 — 이 안이면 신규 가입으로 집계한다
  static const _newUserWindow = Duration(seconds: 60);

  final AuthRepository _auth;
  final SocialSignIn _socialSignIn;
  final Analytics _analytics;
  final String _stagingTestPassword;
  final DateTime Function() _now;

  Future<void> _onEmailLoginSubmitted(
    EmailLoginSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    // 자동완성 공백·붙여넣기 개행이 딸려 와 인증에 실패하는 것을 막는다
    final email = event.email.nonBlankOrNull;
    final password = event.password.nonBlankOrNull;
    if (email == null || password == null) return;
    await _login(
      emit,
      'email',
      () => _auth.signInWithEmail(email: email, password: password),
    );
  }

  void _onLogoTapped(LogoTapped event, Emitter<LoginState> emit) {
    final count = state.logoTapCount + 1;
    final target = switch (count) {
      >= stagingLoginTapThreshold when _stagingTestPassword.isNotEmpty =>
        HiddenLogin.stagingAccounts,
      >= emailLoginTapThreshold => HiddenLogin.email,
      _ => HiddenLogin.none,
    };
    emit(
      state.copyWith(
        logoTapCount: target == HiddenLogin.none ? count : 0,
        hiddenLogin: target,
      ),
    );
  }

  Future<void> _login(
    Emitter<LoginState> emit,
    String provider,
    Future<User> Function() signIn,
  ) async {
    if (state.isLoading) return;
    emit(state.copyWith(isLoading: true, error: () => null));
    _analytics.track(AnalyticsEvents.loginAttempted, {'provider': provider});
    try {
      final user = await signIn();
      _analytics.track(AnalyticsEvents.loginSucceeded, {
        'provider': provider,
        'is_new': '${_now().difference(user.createdAt) < _newUserWindow}',
      });
      emit(
        state.copyWith(
          isLoading: false,
          hiddenLogin: HiddenLogin.none,
          user: user,
        ),
      );
    } on SignInCanceled {
      _trackFailure(provider, 'canceled');
      emit(state.copyWith(isLoading: false));
    } on SignInFailed catch (e) {
      _trackFailure(provider, 'sdk');
      emit(
        state.copyWith(
          isLoading: false,
          error: () => UnexpectedError(e.message),
        ),
      );
    } catch (e) {
      final error = AppError.from(e);
      _trackFailure(provider, error.message);
      emit(state.copyWith(isLoading: false, error: () => error));
    }
  }

  void _trackFailure(String provider, String reason) =>
      _analytics.track(AnalyticsEvents.loginFailed, {
        'provider': provider,
        // GA4 파라미터 값은 100자까지만 저장된다
        'reason': reason.length > 100 ? reason.substring(0, 100) : reason,
      });
}
