/// 앱 전역 상수. iOS 네이티브 앱의 `AppConstants`와 같은 값을 유지한다.
abstract final class AppConstants {
  /// 영상 최대 길이 — 피드백 요청 영상은 최대 3분
  static const maxVideoDuration = Duration(seconds: 180);

  /// 빠른 피드백 영상의 최대 길이
  static const maxQuickFeedbackVideoDuration = Duration(seconds: 60);

  /// 빠른 피드백 요청 한 건의 목표 피드백 수
  static const quickFeedbackTargetCount = 2;

  /// 영상 최대 파일 크기 — Supabase Storage 제한 50MB
  static const maxVideoFileSizeBytes = 50 * 1024 * 1024;

  /// 프로필 이미지 최대 변 길이(px)와 JPEG 품질(0~100)
  static const profileImageMaxDimension = 512.0;
  static const profileImageQuality = 80;

  /// 영상 서명 URL 만료 시간(초)
  static const signedVideoUrlExpirySeconds = 60 * 60;

  static const defaultPageSize = 20;

  /// 피드백 대기 큐 최대 조회 개수
  static const pendingFeedbackFetchLimit = 100;

  static const supportEmail = 'flymate.team.contact@gmail.com';
  static const maxBugReportLength = 2000;
  static const appStoreId = '6801114073';
  static const maxUserNameLength = 30;

  static const maxStudyMembers = 8;
  static const maxOwnedStudies = 3;
  static const maxJoinedStudies = 5;
  static const maxStudyNameLength = 30;
  static const inviteCodeLength = 6;

  static const maxFeedbackLength = 500;
  static const maxCommentLength = 300;
  static const maxReportDetailLength = 300;

  static const maxRecruitTitleLength = 50;
  static const maxRecruitDescriptionLength = 2000;
  static const maxRecruitMembers = 20;
  static const maxRecruitCommentLength = 300;

  static const toastDuration = Duration(seconds: 3);
}

abstract final class PracticeMirrorConstants {
  /// 미소로 판정하는 최소 강도 (0~1).
  /// ML Kit의 미소 확률 기준이며, iOS 네이티브 앱의 ARKit 입꼬리 수치(0.3)와는 척도가 다르다.
  static const smileThreshold = 0.5;

  /// 미소 샘플 최소 간격
  static const sampleInterval = Duration(milliseconds: 100);

  /// 리포트가 만들어지는 최소 측정 시간
  static const minimumReportDuration = Duration(seconds: 10);

  static const reviewMinCompletedReports = 3;
  static const reviewMinSmileRatio = 0.7;
  static const reviewPromptDelay = Duration(milliseconds: 1500);

  /// 1일 1미소 알림 기본 시간 — 자정 기준 분 (09:00)
  static const reminderDefaultMinutes = 9 * 60;
}

/// 저장소 키. 기존 iOS 앱의 UserDefaults 키와 같아야 업데이트한 사용자의 설정이 유지된다.
abstract final class PreferenceKeys {
  static const hasCompletedOnboarding = 'hasCompletedOnboarding';
  static const hasAgreedToTerms = 'hasAgreedToTerms';
  static const hasPromptedNameSetup = 'hasPromptedNameSetup';
  static const completedReportCount = 'practiceMirror.completedReportCount';
  static const reminderEnabled = 'practiceMirror.reminderEnabled';

  /// 자정 기준 분 + 1 (0 = 미설정)
  static const reminderMinutesPlusOne = 'practiceMirror.reminderMinutes';

  /// 최근 미소 유지율 % + 1 (0 = 기록 없음)
  static const recentSmileRatioPercentPlusOne =
      'practiceMirror.recentSmileRatioPercent';
}

abstract final class ServiceUrls {
  static const termsOfService =
      'https://devk4nt.github.io/flymate-site/terms.html';
  static const privacyPolicy =
      'https://devk4nt.github.io/flymate-site/privacy.html';

  /// 초대 링크 랜딩 페이지 — `?code=`를 붙여 공유한다.
  static const inviteLanding =
      'https://devk4nt.github.io/flymate-site/invite.html';
  static const appStore = 'https://apps.apple.com/kr/app/id6801114073';
  static const playStore =
      'https://play.google.com/store/apps/details?id=com.flymate.app';
}
