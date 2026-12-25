import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/domain/entities/study.dart';
import 'package:flymate/presentation/app/main_tab_view.dart';
import 'package:flymate/presentation/app/splash_view.dart';
import 'package:flymate/presentation/features/auth/login_view.dart';
import 'package:flymate/presentation/features/onboarding/onboarding_view.dart';
import 'package:flymate/presentation/features/recruit/recruit_detail_view.dart';
import 'package:flymate/presentation/features/settings/profile_edit_view.dart';
import 'package:flymate/presentation/features/settings/settings_view.dart';
import 'package:flymate/presentation/features/study/study_form_views.dart';
import 'package:flymate/presentation/features/terms_consent/terms_consent_view.dart';
import 'package:flymate/presentation/services/analytics.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';
import 'support/mocks.dart';

/// 끝나지 않는 애니메이션(스켈레톤 등)이 있어 pumpAndSettle 대신 시간을 나눠 흘린다.
Future<void> settle(WidgetTester tester, {int milliseconds = 2000}) async {
  for (var i = 0; i < milliseconds ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> launch(WidgetTester tester, AppHarness app) async {
  mockPlatformChannels(tester);
  tester.view
    ..physicalSize = const Size(1179, 2556)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app.build());
  await settle(tester);
}

void main() {
  testWidgets('로그인하지 않았으면 로그인 화면을 보여준다', (tester) async {
    final app = AppHarness();
    await launch(tester, app);
    expect(find.byType(LoginView), findsOneWidget);
    expect(app.analytics.names, contains(AnalyticsEvents.splashResolved));
    verifyNever(app.registration.requestPermissionAndRegister);
  });

  testWidgets('인증 확인이 끝나지 않으면 6초 뒤 로그인 화면으로 넘어간다', (tester) async {
    final app = AppHarness();
    when(app.auth.currentUser).thenAnswer(
      (_) => Future.delayed(const Duration(seconds: 20), () => null),
    );
    await launch(tester, app);
    expect(find.byType(SplashView), findsOneWidget);
    await settle(tester, milliseconds: 5000);
    expect(find.byType(LoginView), findsOneWidget);
    expect(
      app.analytics.events
          .firstWhere((e) => e.$1 == AnalyticsEvents.splashResolved)
          .$2['timed_out'],
      'true',
    );
    await settle(tester, milliseconds: 15000);
  });

  testWidgets('첫 로그인은 온보딩 → 가이드라인 동의 → 메인 순서로 이어진다', (tester) async {
    final app = AppHarness(user: makeUser(), preferences: {});
    await launch(tester, app);
    expect(find.byType(OnboardingView), findsOneWidget);
    tester.widget<OnboardingView>(find.byType(OnboardingView)).onCompleted();
    await settle(tester);
    expect(find.byType(TermsConsentView), findsOneWidget);
    verifyNever(app.registration.requestPermissionAndRegister);
    tester.widget<TermsConsentView>(find.byType(TermsConsentView)).onAgreed();
    await settle(tester);
    expect(find.byType(MainTabView), findsOneWidget);
    verify(app.registration.requestPermissionAndRegister).called(1);
    expect(app.preferences.values['hasAgreedToTerms'], true);
    // 온보딩을 본 세션에는 공지를 띄우지 않는다
    verifyNever(app.notifications.fetchStartupAnnouncement);
  });

  testWidgets('모든 탭이 내용을 보여주고 다시 열면 화면 기록을 남긴다', (tester) async {
    final app = AppHarness(user: makeUser());
    await launch(tester, app);
    expect(find.text('국내 항공사 영상면접반'), findsWidgets);
    await tester.tap(find.text('모집'));
    await settle(tester);
    expect(find.text('외항사 영상면접 스터디원 모집'), findsOneWidget);
    await tester.tap(find.text('피드백').last);
    await settle(tester);
    expect(find.text('지원 동기 답변 연습'), findsWidgets);
    await tester.tap(find.text('설정').last);
    await settle(tester);
    expect(find.byType(SettingsView), findsOneWidget);
    expect(find.text('김지원'), findsWidgets);
    await tester.tap(find.text('모집').last);
    await settle(tester);
    expect(
      app.analytics.events.where(
        (e) => e.$2['screen_name'] == Screens.recruitList,
      ),
      hasLength(2),
    );
  });

  testWidgets('로그인 전에 받은 초대 링크는 로그인 후 열린다', (tester) async {
    final app = AppHarness();
    await launch(tester, app);
    app.links.add(Uri.parse('flymate://invite?code=ABC123'));
    await settle(tester, milliseconds: 300);
    expect(find.byType(JoinStudyPage), findsNothing);
    app.authStates.add(makeUser());
    await settle(tester);
    expect(find.byType(JoinStudyPage), findsOneWidget);
    expect(find.text('ABC123'), findsOneWidget);
  });

  testWidgets('푸시를 탭하면 스터디 상세를 열고, 없는 스터디면 안내한다', (tester) async {
    final app = AppHarness(user: makeUser());
    await launch(tester, app);
    app.taps.add({'studyId': studyId.toUpperCase()});
    await settle(tester);
    expect(find.text('이번 주는 자기소개 영상을 올려주세요.'), findsOneWidget);
    verify(() => app.studies.fetchStudy(studyId)).called(greaterThan(0));

    when(() => app.studies.fetchStudy(any()))
        .thenAnswer((_) async => throw Exception('없음'));
    app.taps.add({'studyId': 'gone'});
    await settle(tester);
    expect(find.text('내용을 열 수 없어요. 삭제되었거나 연결이 불안정해요.'), findsOneWidget);
    await settle(tester, milliseconds: 5000);
  });

  testWidgets('임시 이름이면 이름 설정을 한 번만 권한다', (tester) async {
    final app = AppHarness(user: makeUser(name: 'User28'));
    await launch(tester, app);
    expect(find.byType(ProfileEditPage), findsOneWidget);
    expect(app.preferences.values['hasPromptedNameSetup'], true);
  });

  testWidgets('로그아웃하면 열린 화면을 닫고 로그인으로 돌아간다', (tester) async {
    final app = AppHarness(user: makeUser());
    await launch(tester, app);
    app.taps.add({'studyId': studyId});
    await settle(tester);
    app.authStates.add(null);
    await settle(tester);
    expect(find.byType(LoginView), findsOneWidget);
    expect(find.byType(MainTabView), findsNothing);
    expect(app.analytics.userIds.last, null);
  });

  testWidgets('모집 글에서 바로 가입을 신청한다', (tester) async {
    final app = AppHarness(user: makeUser());
    final post = makePost(studyId: studyId);
    when(() => app.recruit.fetchPosts(any(), cursor: any(named: 'cursor')))
        .thenAnswer((_) async => [post]);
    when(() => app.recruit.fetchPost(any())).thenAnswer((_) async => post);
    when(() => app.studies.requestJoinByPost(any())).thenAnswer(
      (_) async => JoinRequest(
        id: 'join-1',
        studyId: studyId,
        studyName: '스터디',
        userId: meId,
        userName: '김지원',
        status: JoinRequestStatus.pending,
        createdAt: now,
      ),
    );
    await launch(tester, app);
    app.taps.add({'type': 'recruit_post'});
    await settle(tester);
    await tester.tap(find.text(post.title));
    await settle(tester);
    expect(find.byType(RecruitDetailPage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('가입 신청'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(RecruitDetailPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('가입 신청'));
    await settle(tester, milliseconds: 500);
    expect(find.text('가입 신청 완료'), findsOneWidget);
    await settle(tester, milliseconds: 6000);
  });
}
