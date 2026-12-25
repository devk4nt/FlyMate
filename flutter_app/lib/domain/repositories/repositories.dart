import 'dart:io';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../entities/entities.dart';

typedef ProgressCallback = void Function(double progress);

abstract interface class AuthRepository {
  /// 로컬 세션이 있으면 사용자를, 없으면 null을 반환한다.
  Future<User?> currentUser();
  Future<User> signInWithApple({
    required String idToken,
    required String nonce,
  });
  Future<User> signInWithKakao(String accessToken);

  /// 스토어 심사용 데모 계정 전용 (일반 UI에는 노출되지 않음)
  Future<User> signInWithEmail({
    required String email,
    required String password,
  });
  Future<void> signOut();

  /// Apple 계정은 재인증으로 받은 authorization code로 서버에서 토큰을 revoke한다.
  Future<void> deleteAccount({String? appleAuthorizationCode});

  /// 로그인하면 사용자를, 로그아웃하면 null을 방출한다.
  Stream<User?> observeAuthState();
}

abstract interface class StudyRepository {
  Future<List<Study>> fetchMyStudies();
  Future<Study> fetchStudy(String id);
  Future<Study> createStudy({
    required String name,
    required String description,
    required int maxMembers,
  });
  Future<JoinRequest> requestJoinByCode(String inviteCode);

  /// 모집 글에 연결된 스터디에 초대 코드 없이 참여를 요청한다.
  Future<JoinRequest> requestJoinByPost(String recruitPostId);
  Future<List<JoinRequest>> fetchPendingRequests(String studyId);

  /// 내가 보낸 승인 대기 중인 참여 요청
  Future<List<JoinRequest>> fetchMyJoinRequests();
  Future<void> approveJoinRequest(String requestId);
  Future<void> rejectJoinRequest(String requestId);
  Future<void> cancelJoinRequest(String requestId);
  Future<void> leaveStudy(String id);
  Future<void> deleteStudy(String id);
  Future<void> removeMember({required String studyId, required String userId});
  Future<void> transferOwnership({
    required String studyId,
    required String newOwnerId,
  });
  Future<void> updateNotice(String studyId, String? notice);
  Future<void> updateDeadlines(
    String studyId, {
    required int? videoWeekday,
    required int? feedbackWeekday,
  });
  Future<MemberStats> fetchMemberStats({
    required String studyId,
    required String userId,
  });
}

/// 업로드할 영상 파일과 메타데이터
class VideoFile extends Equatable {
  const VideoFile({required this.file, required this.duration, this.thumbnail});

  final File file;
  final Duration duration;
  final Uint8List? thumbnail;

  @override
  List<Object?> get props => [file.path, duration];
}

abstract interface class VideoRepository {
  Future<List<Video>> fetchVideos(String studyId, {DateTime? cursor});

  /// 여러 스터디의 영상을 최신순으로 통합 조회한다.
  Future<List<Video>> fetchFeedVideos(
    List<String> studyIds, {
    DateTime? cursor,
  });

  /// 내가 아직 피드백하지 않은 스터디원 영상을 오래된 순으로 조회한다.
  Future<List<Video>> fetchPendingFeedbackVideos(
    List<String> studyIds, {
    required String userId,
  });
  Future<Video> fetchVideo(String id);
  Future<Video> uploadVideo({
    required String studyId,
    required String title,
    required VideoFile video,
    String? focusPoints,
    String? feedbackRequest,
    ProgressCallback? onProgress,
  });
  Future<void> deleteVideo(String id);
}

abstract interface class FeedbackRepository {
  Future<List<Feedback>> fetchFeedbacks(String videoId);
  Future<Feedback> createFeedback({
    required String videoId,
    required String content,
    required Duration timestamp,
    List<String> mentionedUserIds = const [],
  });
  Future<List<Feedback>> fetchReceived(String userId, {DateTime? cursor});
  Future<List<Feedback>> fetchGiven(String userId, {DateTime? cursor});

  /// 영상의 피드백이 바뀔 때마다 전체 목록을 방출한다.
  Stream<List<Feedback>> observeFeedbacks(String videoId);
  Future<Feedback> updateFeedback(String id, String content);

  /// 피드백 확인 표시를 켜거나 끈다 (영상 업로더만 가능)
  Future<Feedback> acknowledgeFeedback(String id, {required bool acknowledged});
  Future<void> deleteFeedback(String id);
}

abstract interface class FeedbackCommentRepository {
  Future<List<FeedbackComment>> fetchComments(String feedbackId);

  /// 여러 피드백의 최신 댓글을 1개씩 조회한다 (키: 피드백 ID).
  Future<Map<String, FeedbackComment>> fetchLatestComments(
    List<String> feedbackIds,
  );
  Future<FeedbackComment> createComment({
    required String feedbackId,
    required String content,
    List<String> mentionedUserIds = const [],
  });
  Future<void> deleteComment(String id);
}

abstract interface class QuickFeedbackRepository {
  Future<QuickFeedbackDashboard> fetchDashboard();
  Future<QuickFeedbackRequest> upload({
    required String title,
    required VideoFile video,
    required QuickFeedbackFocusArea focusArea,
    String? feedbackRequest,
    ProgressCallback? onProgress,
  });
  Future<ClaimedQuickFeedback> claim(String requestId);
  Future<void> cancelAssignment(String assignmentId);
  Future<QuickFeedbackReview> submitReview({
    required String assignmentId,
    required String positiveText,
    required String improvementText,
    required QuickFeedbackFocusArea focusArea,
  });
  Future<void> closeRequest(String requestId);
}

/// 모집 글 작성/수정 공용 입력값
class RecruitPostDraft extends Equatable {
  const RecruitPostDraft({
    required this.title,
    required this.description,
    required this.field,
    required this.meetingType,
    this.region,
    required this.schedule,
    required this.startDate,
    this.endDate,
    required this.maxMembers,
    required this.deadline,
    required this.requirement,
    required this.contactMethod,
    this.linkUrl,
  });

  final String title;
  final String description;
  final RecruitField field;
  final RecruitMeetingType meetingType;
  final String? region;
  final String schedule;
  final DateTime startDate;
  final DateTime? endDate;
  final int maxMembers;
  final DateTime deadline;
  final String requirement;
  final String contactMethod;
  final String? linkUrl;

  @override
  List<Object?> get props => [
    title,
    description,
    field,
    meetingType,
    region,
    schedule,
    startDate,
    endDate,
    maxMembers,
    deadline,
    requirement,
    contactMethod,
    linkUrl,
  ];
}

class RecruitPostFilter extends Equatable {
  const RecruitPostFilter({
    this.recruitingOnly = false,
    this.field,
    this.meetingType,
  });

  final bool recruitingOnly;
  final RecruitField? field;
  final RecruitMeetingType? meetingType;

  @override
  List<Object?> get props => [recruitingOnly, field, meetingType];
}

abstract interface class RecruitRepository {
  Future<List<RecruitPost>> fetchPosts(
    RecruitPostFilter filter, {
    DateTime? cursor,
  });
  Future<RecruitPost> fetchPost(String id);
  Future<RecruitPost> createPost(RecruitPostDraft draft);
  Future<RecruitPost> updatePost(String id, RecruitPostDraft draft);
  Future<RecruitPost> linkStudy({
    required String postId,
    required String studyId,
  });
  Future<RecruitPost> closePost(String id);
  Future<RecruitPost> reopenPost(String id, DateTime deadline);
  Future<void> deletePost(String id);
  Future<List<RecruitComment>> fetchComments(String postId);
  Future<RecruitComment> createComment({
    required String postId,
    String? parentId,
    required String content,
  });
  Future<void> deleteComment(String id);
}

abstract interface class NotificationRepository {
  Future<List<AppNotification>> fetchNotifications(
    String userId, {
    DateTime? cursor,
  });
  Future<int> fetchUnreadCount(String userId);

  /// 활성 공지를 알림함에 동기화하고, 아직 팝업으로 표시하지 않은 공지 하나를 반환한다.
  Future<AppNotification?> fetchStartupAnnouncement();
  Future<void> markAsRead(String id);
  Future<void> markAllAsRead(String userId);
  Stream<AppNotification> observeNotifications(String userId);
}

abstract interface class UserRepository {
  Future<User> updateProfile({required String name, Uint8List? profileImage});

  /// FCM 토큰을 등록한다. 기기의 알림 권한 상태를 함께 보고한다.
  Future<void> registerDeviceToken(
    String token, {
    required bool notificationsEnabled,
  });
  Future<void> removeDeviceToken(String token);
  Future<void> updateNotificationSettings({required bool enabled});
  Future<ActivityStats> fetchMyActivityStats();
  Future<ActivityStats> fetchActivityStats(String userId);

  /// 현직자 인증된 사용자 ID 집합 (작성자 이름 옆 인증 뱃지용)
  Future<Set<String>> fetchVerifiedUserIds();
}

abstract interface class ReportRepository {
  Future<void> createReport({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? detail,
  });
  Future<bool> checkAlreadyReported(ReportTargetType type, String targetId);
}

abstract interface class BlockRepository {
  /// 이미 차단한 경우 무시된다. [name]은 차단 목록 표시용으로 비정규화 저장한다.
  Future<void> blockUser(String userId, {required String name});
  Future<void> unblockUser(String userId);
  Future<List<BlockedUser>> fetchBlockedUsers();
}
