import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_constants.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/repositories.dart';
import '../services/analytics.dart';
import '../services/notifications_service.dart';
import '../services/push_registration.dart';
import 'deep_link.dart';

sealed class AppEvent {
  const AppEvent();
}

final class AppStarted extends AppEvent {
  const AppStarted();
}

/// 인증을 기다리다 스플래시 최대 시간이 지났다.
final class SplashTimedOut extends AppEvent {
  const SplashTimedOut();
}

final class OnboardingCompleted extends AppEvent {
  const OnboardingCompleted({this.startsUpload = false});

  /// '첫 영상 올리기'로 끝냈는지
  final bool startsUpload;
}

final class PushPermissionRequested extends AppEvent {
  const PushPermissionRequested();
}

final class TermsAgreed extends AppEvent {
  const TermsAgreed();
}

final class DeepLinkReceived extends AppEvent {
  const DeepLinkReceived(this.link);
  final DeepLink link;
}

final class DeepLinkHandled extends AppEvent {
  const DeepLinkHandled();
}

final class FirstUploadHandled extends AppEvent {
  const FirstUploadHandled();
}

final class _UserChanged extends AppEvent {
  const _UserChanged(this.user);
  final User? user;
}

enum AppStage { splash, login, onboarding, terms, main }

class AppState extends Equatable {
  const AppState({
    this.isResolved = false,
    this.user,
    this.hasCompletedOnboarding = false,
    this.hasAgreedToTerms = false,
    this.didShowOnboarding = false,
    this.startsFirstUpload = false,
    this.pendingLink,
    this.verifiedUserIds = const {},
  });

  /// 첫 인증 확인이 끝났는지 — 그전에는 로그인 화면이 비치지 않도록 스플래시를 유지한다.
  final bool isResolved;
  final User? user;
  final bool hasCompletedOnboarding;
  final bool hasAgreedToTerms;

  /// 온보딩을 본 첫 세션에는 공지 팝업을 보류한다.
  final bool didShowOnboarding;
  final bool startsFirstUpload;

  /// 메인 화면이 처리할 링크. 로그인 전에 받은 링크도 여기서 기다린다.
  final DeepLink? pendingLink;

  /// 이름 옆 현직자 인증 뱃지를 보여줄 사용자
  final Set<String> verifiedUserIds;

  AppStage get stage {
    if (!isResolved) return .splash;
    if (user == null) return .login;
    if (!hasCompletedOnboarding) return .onboarding;
    if (!hasAgreedToTerms) return .terms;
    return .main;
  }

  AppState copyWith({
    bool? isResolved,
    User? Function()? user,
    bool? hasCompletedOnboarding,
    bool? hasAgreedToTerms,
    bool? didShowOnboarding,
    bool? startsFirstUpload,
    DeepLink? Function()? pendingLink,
    Set<String>? verifiedUserIds,
  }) => AppState(
    isResolved: isResolved ?? this.isResolved,
    user: user == null ? this.user : user(),
    hasCompletedOnboarding:
        hasCompletedOnboarding ?? this.hasCompletedOnboarding,
    hasAgreedToTerms: hasAgreedToTerms ?? this.hasAgreedToTerms,
    didShowOnboarding: didShowOnboarding ?? this.didShowOnboarding,
    startsFirstUpload: startsFirstUpload ?? this.startsFirstUpload,
    pendingLink: pendingLink == null ? this.pendingLink : pendingLink(),
    verifiedUserIds: verifiedUserIds ?? this.verifiedUserIds,
  );

  @override
  List<Object?> get props => [
    isResolved,
    user,
    hasCompletedOnboarding,
    hasAgreedToTerms,
    didShowOnboarding,
    startsFirstUpload,
    pendingLink,
    verifiedUserIds,
  ];
}

/// 앱 전체 흐름: 인증 확인 → 로그인 → 온보딩 → 가이드라인 동의 → 메인
class AppBloc extends Bloc<AppEvent, AppState> {
  AppBloc({
    required this._auth,
    required this._users,
    required this._push,
    required this._registration,
    required this._preferences,
    required this._analytics,
    this._links = const Stream.empty(),
  }) : super(const AppState()) {
    on<AppStarted>(_onStarted);
    on<_UserChanged>(_onUserChanged);
    on<SplashTimedOut>((_, emit) => emit(state.copyWith(isResolved: true)));
    on<OnboardingCompleted>((event, emit) async {
      emit(
        state.copyWith(
          hasCompletedOnboarding: true,
          startsFirstUpload: event.startsUpload,
        ),
      );
      await _preferences.setBool(PreferenceKeys.hasCompletedOnboarding, true);
    });
    on<PushPermissionRequested>(
      (_, _) => _registration.requestPermissionAndRegister(),
    );
    on<TermsAgreed>((_, emit) async {
      emit(state.copyWith(hasAgreedToTerms: true));
      await _preferences.setBool(PreferenceKeys.hasAgreedToTerms, true);
    });
    on<DeepLinkReceived>(
      (event, emit) => emit(state.copyWith(pendingLink: () => event.link)),
    );
    on<DeepLinkHandled>(
      (_, emit) => emit(state.copyWith(pendingLink: () => null)),
    );
    on<FirstUploadHandled>(
      (_, emit) => emit(state.copyWith(startsFirstUpload: false)),
    );
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final PushService _push;
  final PushRegistration _registration;
  final SharedPreferencesAsync _preferences;
  final Analytics _analytics;

  /// 앱을 연 초대 링크
  final Stream<Uri> _links;

  final _subscriptions = <StreamSubscription<Object?>>[];

  Future<void> _onStarted(AppStarted event, Emitter<AppState> emit) async {
    void open(DeepLink? link) {
      if (link != null && !isClosed) add(DeepLinkReceived(link));
    }

    void ignore(Object error) => debugPrint('링크 수신 오류: $error');
    _subscriptions
      ..add(
        _links.listen((uri) => open(DeepLink.fromUri(uri)), onError: ignore),
      )
      ..add(
        _push.taps.listen(
          (data) => open(DeepLink.fromPush(data)),
          onError: ignore,
        ),
      );

    final onboarded = await _preferences.getBool(
      PreferenceKeys.hasCompletedOnboarding,
    );
    final agreed = await _preferences.getBool(PreferenceKeys.hasAgreedToTerms);
    emit(
      state.copyWith(
        hasCompletedOnboarding: onboarded ?? false,
        hasAgreedToTerms: agreed ?? false,
      ),
    );

    User? user;
    try {
      user = await _auth.currentUser();
    } catch (e) {
      debugPrint('로그인 정보 조회 실패: $e');
    }
    add(_UserChanged(user));
    _subscriptions.add(
      _auth.observeAuthState().listen((user) => add(_UserChanged(user))),
    );
  }

  Future<void> _onUserChanged(
    _UserChanged event,
    Emitter<AppState> emit,
  ) async {
    final user = event.user;
    final isNewLogin = user != null && user.id != state.user?.id;
    _analytics.setUserId(user?.id);
    emit(
      state.copyWith(
        isResolved: true,
        user: () => user,
        didShowOnboarding:
            state.didShowOnboarding ||
            user != null && !state.hasCompletedOnboarding,
      ),
    );
    if (!isNewLogin) return;
    try {
      emit(
        state.copyWith(verifiedUserIds: await _users.fetchVerifiedUserIds()),
      );
    } catch (_) {
      // 뱃지만 보이지 않으므로 넘어간다
    }
  }

  @override
  void onTransition(Transition<AppEvent, AppState> transition) {
    super.onTransition(transition);
    // 온보딩·동의 화면 위에 시스템 팝업이 겹치지 않도록 메인에 도착했을 때 요청한다
    if (transition.currentState.stage != .main &&
        transition.nextState.stage == .main) {
      add(const PushPermissionRequested());
    }
  }

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
