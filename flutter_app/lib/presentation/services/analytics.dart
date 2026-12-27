import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';

/// 분석 이벤트 추상화. 이메일 등 개인정보는 파라미터에 절대 넣지 않는다.
abstract interface class Analytics {
  void track(String name, [Map<String, String> parameters = const {}]);

  /// GA4 User-ID. null이면 해제(로그아웃)한다.
  void setUserId(String? userId);
}

class NoopAnalytics implements Analytics {
  const NoopAnalytics();

  @override
  void track(String name, [Map<String, String> parameters = const {}]) {}

  @override
  void setUserId(String? userId) {}
}

class FirebaseAnalyticsService implements Analytics {
  const FirebaseAnalyticsService(this._firebase);

  final FirebaseAnalytics _firebase;

  @override
  void track(String name, [Map<String, String> parameters = const {}]) {
    if (name == AnalyticsEvents.screenView) {
      final screen = parameters['screen_name'];
      unawaited(
        _firebase.logScreenView(screenName: screen, screenClass: screen),
      );
      return;
    }
    unawaited(_firebase.logEvent(name: name, parameters: {...parameters}));
  }

  // iOS 네이티브 앱이 대문자 UUID를 보냈으므로 같은 사용자로 집계되도록 맞춘다
  @override
  void setUserId(String? userId) =>
      unawaited(_firebase.setUserId(id: userId?.toUpperCase()));
}

extension AnalyticsX on Analytics {
  void trackScreen(String name) => track(AnalyticsEvents.screenView, {
    'screen_name': name,
    'screen_class': name,
  });
}

/// 이벤트 이름 — GA4 집계 키이므로 iOS 네이티브 앱과 같은 값을 유지한다.
abstract final class AnalyticsEvents {
  static const smileMirrorOpened = 'smile_mirror_opened';
  static const smilePracticeStarted = 'smile_practice_started';
  static const smileReportShown = 'smile_report_shown';
  static const smileReportShared = 'smile_report_shared';
  static const smileReminderEnabled = 'smile_reminder_enabled';
  static const smilePracticeAbandoned = 'smile_practice_abandoned';
  static const screenView = 'screen_view';
  static const studyJoinRequested = 'study_join_requested';
  static const videoUploaded = 'video_uploaded';
  static const feedbackWritten = 'feedback_written';
  static const splashResolved = 'splash_resolved';
  static const loginAttempted = 'login_attempted';
  static const loginSucceeded = 'login_succeeded';
  static const loginFailed = 'login_failed';
}

abstract final class Screens {
  static const login = 'Login';
  static const onboarding = 'Onboarding';
  static const termsConsent = 'TermsConsent';
  static const studyList = 'StudyList';
  static const studyDetail = 'StudyDetail';
  static const studyCreate = 'StudyCreate';
  static const joinStudy = 'JoinStudy';
  static const studyManagement = 'StudyManagement';
  static const memberManagement = 'MemberManagement';
  static const joinRequestManagement = 'JoinRequestManagement';
  static const memberStats = 'MemberStats';
  static const videoFeed = 'VideoFeed';
  static const videoUpload = 'VideoUpload';
  static const videoFeedbackSheet = 'VideoFeedbackSheet';
  static const feedbackWrite = 'FeedbackWrite';
  static const feedbackEdit = 'FeedbackEdit';
  static const feedbackList = 'FeedbackList';
  static const feedbackCommentList = 'FeedbackCommentList';
  static const feedbackManagement = 'FeedbackManagement';
  static const quickFeedbackHub = 'QuickFeedbackHub';
  static const quickFeedbackRequestDetail = 'QuickFeedbackRequestDetail';
  static const recruitList = 'RecruitList';
  static const recruitDetail = 'RecruitDetail';
  static const recruitCreate = 'RecruitCreate';
  static const practiceMirror = 'PracticeMirror';
  static const notificationList = 'NotificationList';
  static const announcementDetail = 'AnnouncementDetail';
  static const settings = 'Settings';
  static const profileEdit = 'ProfileEdit';
  static const myActivity = 'MyActivity';
  static const blockedUsers = 'BlockedUsers';
  static const report = 'Report';
  static const bugReport = 'BugReport';
}
