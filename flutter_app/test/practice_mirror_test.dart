import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/app_constants.dart';
import 'package:flymate/presentation/features/practice_mirror/practice_mirror_bloc.dart';
import 'package:flymate/presentation/features/practice_mirror/smile_report.dart';
import 'package:flymate/presentation/services/analytics.dart';
import 'package:flymate/presentation/services/notifications_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'support/mocks.dart';

class _MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {}

void main() {
  late FakePreferences preferences;
  late MockLocalNotifications notifications;
  late SpyAnalytics analytics;
  late PracticeMirrorBloc bloc;
  late DateTime clock;

  setUp(() {
    preferences = FakePreferences();
    notifications = MockLocalNotifications();
    when(
      () => notifications.rescheduleSmileReminders(
        minutesFromMidnight: any(named: 'minutesFromMidnight'),
        recentSmileRatioPercent: any(named: 'recentSmileRatioPercent'),
      ),
    ).thenAnswer((_) async {});
    analytics = SpyAnalytics();
    clock = DateTime(2026);
    bloc = PracticeMirrorBloc(
      preferences: preferences,
      notifications: notifications,
      analytics: analytics,
      now: () => clock,
    );
  });

  Future<void> analyze(
    double? score, {
    required int frames,
    int every = 100,
  }) async {
    for (var i = 0; i < frames; i++) {
      bloc.add(FaceAnalyzed(score));
      await pumpEventQueue(times: 1);
      clock = clock.add(Duration(milliseconds: every));
    }
    await pumpEventQueue();
  }

  Future<void> send(PracticeMirrorEvent event) async {
    bloc.add(event);
    await pumpEventQueue();
  }

  test('시작 전에는 샘플을 쌓지 않는다', () async {
    await analyze(0.9, frames: 5);
    expect(bloc.state.samples, isEmpty);
    expect(bloc.state.isSmiling, true);
  });

  test('분석 속도가 달라도 측정 시간은 흐른 시간과 같다', () async {
    await send(const PracticeStarted());
    await analyze(0.9, frames: 41, every: 250);
    expect(bloc.state.measuredDuration.inMilliseconds, closeTo(10000, 300));
  });

  test('얼굴이 사라진 동안은 세지 않는다', () async {
    await send(const PracticeStarted());
    await analyze(0.9, frames: 10);
    await analyze(null, frames: 50);
    await analyze(0.9, frames: 10);
    expect(bloc.state.samples, hasLength(20));
  });

  test('10초를 못 채우면 리포트 없이 준비 상태로 돌아간다', () async {
    await send(const PracticeStarted());
    await analyze(0.9, frames: 50);
    await send(const PracticeStopped());
    expect(bloc.state.phase, PracticePhase.ready);
    expect(bloc.state.showsShortSessionNotice, true);
    expect(analytics.names, isNot(contains(AnalyticsEvents.smileReportShown)));
  });

  test('리포트를 만들고 최근 유지율로 알림을 다시 예약한다', () async {
    preferences.values.addAll({
      PreferenceKeys.reminderEnabled: true,
      PreferenceKeys.reminderMinutesPlusOne: 601,
    });
    await send(const PracticeStarted());
    await analyze(0.9, frames: 75);
    await analyze(0.1, frames: 75);
    await send(const PracticeStopped());
    expect(bloc.state.phase, PracticePhase.finished);
    expect(bloc.state.smileRatio, closeTo(0.5, 0.01));
    expect(
      preferences.values[PreferenceKeys.recentSmileRatioPercentPlusOne],
      51,
    );
    verify(
      () => notifications.rescheduleSmileReminders(
        minutesFromMidnight: 600,
        recentSmileRatioPercent: 50,
      ),
    ).called(1);
  });

  test('세 번째 리포트의 유지율이 높으면 평가를 요청한다', () async {
    preferences.values[PreferenceKeys.completedReportCount] = 2;
    await send(const PracticeStarted());
    await analyze(0.9, frames: 120);
    await send(const PracticeStopped());
    expect(bloc.state.requestsReview, false);
    await Future<void>.delayed(
      PracticeMirrorConstants.reviewPromptDelay +
          const Duration(milliseconds: 100),
    );
    expect(bloc.state.requestsReview, true);
  });

  test('연습 없이 닫으면 이탈로 기록하고, 시작했으면 기록하지 않는다', () async {
    await bloc.close();
    expect(analytics.names, [AnalyticsEvents.smilePracticeAbandoned]);

    final started = PracticeMirrorBloc(
      preferences: preferences,
      notifications: notifications,
      analytics: analytics,
    )..add(const PracticeStarted());
    await pumpEventQueue();
    await started.close();
    expect(
      analytics.names.where((n) => n == AnalyticsEvents.smilePracticeAbandoned),
      hasLength(1),
    );
  });

  test('긴 그래프는 평균을 유지하며 240개 이하로 줄인다', () {
    final samples = List.generate(1800, (i) => i.isEven ? 1.0 : 0.0);
    final points = downsample(samples);
    expect(points.length, lessThanOrEqualTo(240));
    expect(points.every((p) => p == 0.5), true);
    expect(downsample(const []), isEmpty);
  });

  test('미소 알림은 지난 시각을 빼고 7일 안에서 예약한다', () {
    tz_data.initializeTimeZones();
    final seoul = tz.getLocation('Asia/Seoul');
    final noon = tz.TZDateTime(seoul, 2026, 12, 28, 12);
    final past = LocalNotifications.smileReminderTimes(noon, 9 * 60);
    expect(past, hasLength(6));
    expect(past.first, tz.TZDateTime(seoul, 2026, 12, 29, 9));
    expect(past.last, tz.TZDateTime(seoul, 2027, 1, 3, 9));
    expect(
      LocalNotifications.smileReminderTimes(noon, 20 * 60 + 30),
      hasLength(7),
    );
  });

  testWidgets('미소 알림을 끄면 iOS 1.x가 예약한 알림도 지운다', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.flymate.app/legacy_smile_reminders'),
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    final plugin = _MockPlugin();
    when(() => plugin.cancel(id: any(named: 'id'))).thenAnswer((_) async {});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await LocalNotifications(plugin).cancelSmileReminders();
    debugDefaultTargetPlatformOverride = null;
    expect(calls, ['cancel']);
    verify(() => plugin.cancel(id: any(named: 'id'))).called(7);
  });
}
