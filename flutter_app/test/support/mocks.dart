import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/video_cache.dart';
import 'package:flymate/domain/entities/notification.dart';
import 'package:flymate/domain/entities/quick_feedback.dart';
import 'package:flymate/domain/entities/recruit.dart';
import 'package:flymate/domain/entities/report.dart';
import 'package:flymate/domain/entities/user.dart';
import 'package:flymate/domain/repositories/repositories.dart';
import 'package:flymate/presentation/app/app.dart';
import 'package:flymate/presentation/app/app_bloc.dart';
import 'package:flymate/presentation/services/analytics.dart';
import 'package:flymate/presentation/services/device_services.dart';
import 'package:flymate/presentation/services/notifications_service.dart';
import 'package:flymate/presentation/services/push_registration.dart';
import 'package:flymate/presentation/services/social_sign_in.dart';
import 'package:flymate/presentation/services/video_processor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';

class MockAuth extends Mock implements AuthRepository {}

class MockStudies extends Mock implements StudyRepository {}

class MockVideos extends Mock implements VideoRepository {}

class MockFeedbacks extends Mock implements FeedbackRepository {}

class MockComments extends Mock implements FeedbackCommentRepository {}

class MockQuick extends Mock implements QuickFeedbackRepository {}

class MockRecruit extends Mock implements RecruitRepository {}

class MockNotifications extends Mock implements NotificationRepository {}

class MockUsers extends Mock implements UserRepository {}

class MockReports extends Mock implements ReportRepository {}

class MockBlocks extends Mock implements BlockRepository {}

class MockLocalNotifications extends Mock implements LocalNotifications {}

class MockPush extends Mock implements PushService {}

class MockRegistration extends Mock implements PushRegistration {}

class MockSocialSignIn extends Mock implements SocialSignIn {}

class MockImageCache extends Mock implements ImageDiskCache {}

class MockVideoCache extends Mock implements VideoCache {}

/// 기록만 하는 분석
class SpyAnalytics implements Analytics {
  final events = <(String, Map<String, String>)>[];
  final userIds = <String?>[];

  Iterable<String> get names => events.map((e) => e.$1);

  @override
  void track(String name, [Map<String, String> parameters = const {}]) =>
      events.add((name, parameters));

  @override
  void setUserId(String? userId) => userIds.add(userId);
}

/// 메모리에만 저장하는 설정
class FakePreferences extends Fake implements SharedPreferencesAsync {
  FakePreferences([Map<String, Object> values = const {}])
    : values = {...values};

  final Map<String, Object> values;

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;
  @override
  Future<int?> getInt(String key) async => values[key] as int?;
  @override
  Future<String?> getString(String key) async => values[key] as String?;
  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;
  @override
  Future<void> setInt(String key, int value) async => values[key] = value;
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
  @override
  Future<void> remove(String key) async => values.remove(key);
}

void registerFallbacks() {
  registerFallbackValue(const RecruitPostFilter());
  registerFallbackValue(ReportTargetType.recruitPost);
  registerFallbackValue(ReportReason.values.first);
  registerFallbackValue(QuickFeedbackFocusArea.overall);
  registerFallbackValue(
    RecruitPostDraft(
      title: '',
      description: '',
      field: RecruitField.etc,
      meetingType: RecruitMeetingType.online,
      schedule: '',
      startDate: now,
      maxMembers: 1,
      deadline: now,
      requirement: '',
      contactMethod: '',
    ),
  );
}

/// 로그인한 사용자와 기본 응답이 준비된 앱 전체
class AppHarness {
  AppHarness({User? user, Map<String, Object>? preferences})
    : preferences = FakePreferences(
        preferences ??
            {'hasCompletedOnboarding': true, 'hasAgreedToTerms': true},
      ) {
    registerFallbacks();
    when(auth.currentUser).thenAnswer((_) async => user);
    when(auth.observeAuthState).thenAnswer((_) => authStates.stream);
    when(users.fetchVerifiedUserIds).thenAnswer((_) async => {otherId});
    when(studies.fetchMyStudies).thenAnswer((_) async => [makeStudy()]);
    when(studies.fetchMyJoinRequests).thenAnswer((_) async => []);
    when(() => studies.fetchStudy(any())).thenAnswer((_) async => makeStudy());
    when(() => studies.fetchPendingRequests(any())).thenAnswer((_) async => []);
    when(() => videos.fetchVideos(any(), cursor: any(named: 'cursor')))
        .thenAnswer((_) async => [makeVideo()]);
    when(
      () => videos.fetchPendingFeedbackVideos(
        any(),
        userId: any(named: 'userId'),
      ),
    ).thenAnswer((_) async => [makeVideo()]);
    when(quick.fetchDashboard).thenAnswer(
      (_) async => QuickFeedbackDashboard(myRequests: [makeRequest()]),
    );
    when(() => recruit.fetchPosts(any(), cursor: any(named: 'cursor')))
        .thenAnswer((_) async => [makePost()]);
    when(() => recruit.fetchPost(any())).thenAnswer((_) async => makePost());
    when(() => recruit.fetchComments(any()))
        .thenAnswer((_) async => [makeRecruitComment()]);
    when(() => notifications.fetchUnreadCount(any()))
        .thenAnswer((_) async => 3);
    when(
      () =>
          notifications.fetchNotifications(any(), cursor: any(named: 'cursor')),
    ).thenAnswer(
      (_) async => [
        makeNotification(),
        makeNotification(id: 'n2', isRead: true),
      ],
    );
    when(() => notifications.observeNotifications(any()))
        .thenAnswer((_) => liveNotifications.stream);
    when(notifications.fetchStartupAnnouncement).thenAnswer((_) async => null);
    when(() => notifications.markAsRead(any())).thenAnswer((_) async {});
    when(blocks.fetchBlockedUsers).thenAnswer((_) async => []);
    when(() => push.taps).thenAnswer((_) => taps.stream);
    when(push.isPermissionGranted).thenAnswer((_) async => true);
    when(registration.requestPermissionAndRegister).thenAnswer((_) async {});
    when(registration.unregister).thenAnswer((_) async {});
    when(imageCache.sizeInBytes).thenAnswer((_) async => 0);
  }

  final auth = MockAuth();
  final studies = MockStudies();
  final videos = MockVideos();
  final feedbacks = MockFeedbacks();
  final comments = MockComments();
  final quick = MockQuick();
  final recruit = MockRecruit();
  final notifications = MockNotifications();
  final users = MockUsers();
  final reports = MockReports();
  final blocks = MockBlocks();
  final push = MockPush();
  final registration = MockRegistration();
  final imageCache = MockImageCache();
  final analytics = SpyAnalytics();
  final FakePreferences preferences;

  final authStates = StreamController<User?>.broadcast();
  final liveNotifications = StreamController<AppNotification>.broadcast();
  final taps = StreamController<Map<String, dynamic>>.broadcast();
  final links = StreamController<Uri>.broadcast();

  AppBloc makeAppBloc() => AppBloc(
    auth: auth,
    users: users,
    push: push,
    registration: registration,
    preferences: preferences,
    analytics: analytics,
    links: links.stream,
  );

  Widget build({Widget child = const FlyMateApp()}) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<AuthRepository>.value(value: auth),
      RepositoryProvider<StudyRepository>.value(value: studies),
      RepositoryProvider<VideoRepository>.value(value: videos),
      RepositoryProvider<FeedbackRepository>.value(value: feedbacks),
      RepositoryProvider<FeedbackCommentRepository>.value(value: comments),
      RepositoryProvider<QuickFeedbackRepository>.value(value: quick),
      RepositoryProvider<RecruitRepository>.value(value: recruit),
      RepositoryProvider<NotificationRepository>.value(value: notifications),
      RepositoryProvider<UserRepository>.value(value: users),
      RepositoryProvider<ReportRepository>.value(value: reports),
      RepositoryProvider<BlockRepository>.value(value: blocks),
      RepositoryProvider<Analytics>.value(value: analytics),
      RepositoryProvider<PushService>.value(value: push),
      RepositoryProvider<LocalNotifications>.value(
        value: MockLocalNotifications(),
      ),
      RepositoryProvider<SharedPreferencesAsync>.value(value: preferences),
      RepositoryProvider<PushRegistration>.value(value: registration),
      RepositoryProvider<SocialSignIn>.value(value: MockSocialSignIn()),
      RepositoryProvider<VideoCache>.value(value: MockVideoCache()),
      RepositoryProvider<VideoProcessor>.value(value: const VideoProcessor()),
      RepositoryProvider<ImageDiskCache>.value(value: imageCache),
      RepositoryProvider<SupportMail>.value(value: const SupportMail()),
    ],
    child: BlocProvider(
      lazy: false,
      create: (_) => makeAppBloc()..add(const AppStarted()),
      child: child,
    ),
  );
}

/// 가속도 센서 등 테스트 환경에 없는 플랫폼 채널을 조용히 만든다.
void mockPlatformChannels(WidgetTester tester) {
  PackageInfo.setMockInitialValues(
    appName: 'FlyMate',
    packageName: 'com.flymate.app',
    version: '2.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  for (final name in [
    'dev.fluttercommunity.plus/sensors/user_accel',
    'dev.fluttercommunity.plus/sensors/method',
    'app_badge_plus',
  ]) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(name),
      (_) async => null,
    );
  }
}
