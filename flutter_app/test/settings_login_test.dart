import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/app_constants.dart';
import 'package:flymate/core/app_error.dart';
import 'package:flymate/domain/entities/user.dart';
import 'package:flymate/presentation/features/auth/login_bloc.dart';
import 'package:flymate/presentation/features/bug_report/bug_report.dart';
import 'package:flymate/presentation/features/settings/settings_bloc.dart';
import 'package:flymate/presentation/services/analytics.dart';
import 'package:flymate/presentation/services/social_sign_in.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';
import 'support/mocks.dart';

void main() {
  late MockAuth auth;
  late MockUsers users;
  late MockPush push;
  late MockRegistration registration;
  late MockLocalNotifications notifications;
  late MockSocialSignIn social;
  late FakePreferences preferences;
  late SpyAnalytics analytics;

  setUp(() {
    auth = MockAuth();
    users = MockUsers();
    push = MockPush();
    registration = MockRegistration();
    notifications = MockLocalNotifications();
    social = MockSocialSignIn();
    preferences = FakePreferences();
    analytics = SpyAnalytics();
    when(registration.register).thenAnswer((_) async {});
    when(registration.unregister).thenAnswer((_) async {});
    when(notifications.cancelSmileReminders).thenAnswer((_) async {});
    when(
      () => notifications.rescheduleSmileReminders(
        minutesFromMidnight: any(named: 'minutesFromMidnight'),
        recentSmileRatioPercent: any(named: 'recentSmileRatioPercent'),
      ),
    ).thenAnswer((_) async {});
  });

  SettingsBloc settings() {
    final cache = MockImageCache();
    when(cache.sizeInBytes).thenAnswer((_) async => 10);
    return SettingsBloc(
      auth: auth,
      users: users,
      push: push,
      registration: registration,
      notifications: notifications,
      socialSignIn: social,
      preferences: preferences,
      imageCache: cache,
      analytics: analytics,
    );
  }

  group('설정', () {
    test('권한을 거부한 상태에서 푸시를 켜면 시스템 설정으로 안내한다', () async {
      when(push.isPermissionGranted).thenAnswer((_) async => false);
      when(push.requestPermission).thenAnswer((_) async => false);
      final bloc = settings()..add(const SettingsStarted());
      await pumpEventQueue();
      expect(bloc.state.isPushEnabled, false);
      bloc.add(const PushToggled(isEnabled: true));
      await pumpEventQueue();
      expect(bloc.state.permissionPrompt, isNotNull);
      expect(bloc.state.isPushEnabled, false);
    });

    test('푸시 설정을 저장하지 못하면 토글을 되돌린다', () async {
      when(() => users.updateNotificationSettings(enabled: false))
          .thenThrow(Exception());
      final bloc = settings()..add(const PushToggled(isEnabled: false));
      await pumpEventQueue();
      expect(bloc.state.isPushEnabled, true);
      expect(bloc.state.message, isNotNull);
    });

    test('미소 알림을 켜면 iOS 앱과 같은 형식으로 저장하고, 끄면 취소한다', () async {
      when(notifications.requestPermission).thenAnswer((_) async => true);
      final bloc = settings()..add(const SmileReminderToggled(isEnabled: true));
      await pumpEventQueue();
      expect(preferences.values[PreferenceKeys.reminderMinutesPlusOne], 541);
      expect(analytics.names, [AnalyticsEvents.smileReminderEnabled]);
      bloc.add(const SmileReminderToggled(isEnabled: false));
      await pumpEventQueue();
      expect(preferences.values[PreferenceKeys.reminderEnabled], false);
      verify(notifications.cancelSmileReminders).called(1);
    });

    test('로그아웃은 푸시 토큰을 먼저 지운다', () async {
      when(auth.signOut).thenAnswer((_) async {});
      settings().add(const SignOutConfirmed());
      await pumpEventQueue();
      verifyInOrder([registration.unregister, auth.signOut]);
    });

    test('Apple 재인증을 취소하면 탈퇴하지 않는다', () async {
      when(social.apple).thenThrow(const SignInCanceled());
      final bloc = settings()
        ..add(const AccountDeletionConfirmed(AuthProvider.apple));
      await pumpEventQueue();
      verifyNever(
        () => auth.deleteAccount(
          appleAuthorizationCode: any(named: 'appleAuthorizationCode'),
        ),
      );
      expect(bloc.state.isProcessing, false);
      expect(bloc.state.message, null);
    });
  });

  group('로그인', () {
    LoginBloc login() =>
        LoginBloc(auth: auth, socialSignIn: social, analytics: analytics);

    test('성공하면 사용자와 분석 이벤트를 남긴다', () async {
      when(social.kakao).thenAnswer((_) async => 'token');
      when(() => auth.signInWithKakao('token'))
          .thenAnswer((_) async => makeUser());
      final bloc = login()..add(const KakaoLoginRequested());
      await pumpEventQueue();
      expect(bloc.state.isLoading, false);
      expect(analytics.names, [
        AnalyticsEvents.loginAttempted,
        AnalyticsEvents.loginSucceeded,
      ]);
    });

    test('취소는 오류로 보여주지 않는다', () async {
      when(social.kakao).thenThrow(const SignInCanceled());
      final bloc = login()..add(const KakaoLoginRequested());
      await pumpEventQueue();
      expect(bloc.state.error, null);
      expect(bloc.state.isLoading, false);
    });

    test('실패 사유를 보여준다', () async {
      when(social.kakao).thenAnswer((_) async => 'token');
      when(() => auth.signInWithKakao(any()))
          .thenThrow(const NetworkError.noConnection());
      final bloc = login()..add(const KakaoLoginRequested());
      await pumpEventQueue();
      expect(bloc.state.error, isNotNull);
      expect(analytics.names, contains(AnalyticsEvents.loginFailed));
    });
  });

  test('카카오 내부 이메일은 노출하지 않고 임시 이름을 구분한다', () {
    expect(makeUser(name: 'User').hasPlaceholderName, true);
    expect(makeUser(name: 'User28').hasPlaceholderName, true);
    expect(makeUser(name: 'Userin').hasPlaceholderName, false);
    expect(
      User(
        id: '1',
        email: '1@kakao.flymate.app',
        name: '',
        provider: AuthProvider.kakao,
        createdAt: now,
      ).displayEmail,
      '카카오 계정',
    );
  });

  test('천천히 움직이면 흔들기로 보지 않는다', () {
    final recognizer = ShakeRecognizer();
    final start = DateTime(2026);
    expect([
      for (var i = 0; i < 20; i++)
        recognizer.add(0.3, start.add(Duration(milliseconds: 50 * i))),
    ], everyElement(false));
  });
}
