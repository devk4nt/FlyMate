import '../core/extensions.dart';
import '../domain/entities/entities.dart';
import 'supabase_support.dart';

/// DB row(JSON) → 도메인 모델 변환. 알 수 없는 enum 값은 iOS 앱과 같은 기본값으로 폴백한다.
abstract final class Mappers {
  static DateTime date(Object? value) =>
      DateTime.tryParse('$value') ?? DateTime.now();

  static DateTime? dateOrNull(Object? value) =>
      value == null ? null : date(value);

  static List<String> _ids(Object? value) =>
      (value as List?)?.cast<String>() ?? const [];

  static List<T> list<T>(Object? rows, T Function(Json) mapper) =>
      (rows as List? ?? const []).cast<Json>().map(mapper).toList();

  static User user(Json j) => User(
    id: j['id'] as String,
    email: j['email'] as String,
    name: j['name'] as String,
    profileImageUrl: j['profile_image_url'] as String?,
    provider: AuthProvider.values.asNameMap()[j['provider']] ?? .apple,
    createdAt: date(j['created_at']),
  );

  static ActivityStats activityStats(Json j) => ActivityStats(
    studiesCount: j['studies_count'] as int,
    videosUploadedCount: j['videos_uploaded_count'] as int,
    feedbackReceivedCount: j['feedback_received_count'] as int,
    feedbackGivenCount: j['feedback_given_count'] as int,
  );

  static BlockedUser blockedUser(Json j) => BlockedUser(
    id: j['blocked_id'] as String,
    name: j['blocked_name'] as String,
    blockedAt: date(j['created_at']),
  );

  static Study study(Json j, List<StudyMember> members) => Study(
    id: j['id'] as String,
    name: j['name'] as String,
    description: j['description'] as String,
    ownerId: j['owner_id'] as String,
    inviteCode: j['invite_code'] as String,
    maxMembers: j['max_members'] as int,
    members: members,
    createdAt: date(j['created_at']),
    notice: j['notice'] as String?,
    noticeUpdatedAt: dateOrNull(j['notice_updated_at']),
    videoDeadlineWeekday: j['video_deadline_weekday'] as int?,
    feedbackDeadlineWeekday: j['feedback_deadline_weekday'] as int?,
  );

  static StudyMember studyMember(Json j) => StudyMember(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    userName: j['user_name'] as String,
    profileImageUrl: j['profile_image_url'] as String?,
    role: MemberRole.values.asNameMap()[j['role']] ?? .member,
    joinedAt: date(j['joined_at']),
  );

  static MemberStats memberStats(Json j) => MemberStats(
    userId: j['user_id'] as String,
    studyId: j['study_id'] as String,
    feedbackGivenCount: j['feedback_given_count'] as int,
    feedbackReceivedCount: j['feedback_received_count'] as int,
    videosUploadedCount: j['videos_uploaded_count'] as int,
    joinedAt: date(j['joined_at']),
  );

  static JoinRequest joinRequest(Json j) => JoinRequest(
    id: j['id'] as String,
    studyId: j['study_id'] as String,
    studyName: j['study_name'] as String,
    userId: j['user_id'] as String,
    userName: j['user_name'] as String,
    profileImageUrl: j['profile_image_url'] as String?,
    status: JoinRequestStatus.values.asNameMap()[j['status']] ?? .pending,
    createdAt: date(j['created_at']),
    respondedAt: dateOrNull(j['responded_at']),
  );

  /// [videoUrl]은 조회 시점에 발급한 서명 URL — `video_url` 컬럼은 재생에 쓰지 않는다.
  static Video video(Json j, Uri videoUrl) => Video(
    id: j['id'] as String,
    studyId: j['study_id'] as String,
    uploaderId: j['uploader_id'] as String,
    uploaderName: j['uploader_name'] as String,
    title: j['title'] as String,
    videoUrl: videoUrl,
    thumbnailUrl: j['thumbnail_url'] as String?,
    duration: durationFromSeconds(j['duration_seconds'] as num),
    feedbackCount: j['feedback_count'] as int,
    focusPoints: j['focus_points'] as String?,
    feedbackRequest: j['feedback_request'] as String?,
    createdAt: date(j['created_at']),
  );

  static Feedback feedback(Json j) => Feedback(
    id: j['id'] as String,
    videoId: j['video_id'] as String,
    studyId: j['study_id'] as String,
    authorId: j['author_id'] as String,
    authorName: j['author_name'] as String,
    authorProfileUrl: j['author_profile_url'] as String?,
    content: j['content'] as String,
    timestamp: durationFromSeconds(j['timestamp_seconds'] as num),
    createdAt: date(j['created_at']),
    mentionedUserIds: _ids(j['mentioned_user_ids']),
    commentCount: j['comment_count'] as int? ?? 0,
    acknowledgedAt: dateOrNull(j['acknowledged_at']),
  );

  static FeedbackComment feedbackComment(Json j) => FeedbackComment(
    id: j['id'] as String,
    feedbackId: j['feedback_id'] as String,
    studyId: j['study_id'] as String,
    authorId: j['author_id'] as String,
    authorName: j['author_name'] as String,
    authorProfileUrl: j['author_profile_url'] as String?,
    content: j['content'] as String,
    mentionedUserIds: _ids(j['mentioned_user_ids']),
    createdAt: date(j['created_at']),
  );

  static QuickFeedbackFocusArea _focusArea(Object? value) =>
      QuickFeedbackFocusArea.values.asNameMap()[value] ?? .overall;

  static QuickFeedbackRequest quickFeedbackRequest(Json j, {Uri? videoUrl}) =>
      QuickFeedbackRequest(
        id: j['id'] as String,
        uploaderId: j['uploader_id'] as String,
        uploaderName: j['uploader_name'] as String,
        uploaderProfileUrl: j['uploader_profile_url'] as String?,
        title: j['title'] as String,
        videoUrl: videoUrl,
        thumbnailUrl: j['thumbnail_url'] as String?,
        duration: durationFromSeconds(j['duration_seconds'] as num),
        focusArea: _focusArea(j['focus_area']),
        feedbackRequest: j['feedback_request'] as String?,
        status:
            QuickFeedbackRequestStatus.values.asNameMap()[j['status']] ??
            .closed,
        feedbackCount: j['feedback_count'] as int,
        targetFeedbackCount: j['target_feedback_count'] as int,
        expiresAt: date(j['expires_at']),
        createdAt: date(j['created_at']),
      );

  /// 풀 목록 항목. 서버가 요청자 신원·영상·썸네일을 내려주지 않으므로 비워둔다.
  static QuickFeedbackRequest availableQuickFeedbackRequest(Json j) =>
      QuickFeedbackRequest(
        id: j['id'] as String,
        uploaderId: '',
        uploaderName: '',
        title: j['title'] as String,
        duration: durationFromSeconds(j['duration_seconds'] as num),
        focusArea: _focusArea(j['focus_area']),
        status: .open,
        feedbackCount: j['feedback_count'] as int,
        targetFeedbackCount: j['target_feedback_count'] as int,
        expiresAt: date(j['expires_at']),
        createdAt: date(j['created_at']),
      );

  static QuickFeedbackReview quickFeedbackReview(Json j) => QuickFeedbackReview(
    id: j['id'] as String,
    requestId: j['request_id'] as String,
    reviewerId: j['reviewer_id'] as String,
    reviewerName: j['reviewer_name'] as String,
    reviewerProfileUrl: j['reviewer_profile_url'] as String?,
    positiveText: j['positive_text'] as String,
    improvementText: j['improvement_text'] as String,
    focusArea: _focusArea(j['focus_area']),
    createdAt: date(j['created_at']),
  );

  static AppNotification notification(Json j) => AppNotification(
    id: j['id'] as String,
    recipientId: j['recipient_id'] as String,
    type: NotificationType.values.firstWhere(
      (t) => t.rawValue == j['type'],
      orElse: () => .feedbackOnMyVideo,
    ),
    title: j['title'] as String,
    body: j['body'] as String,
    videoId: j['reference_video_id'] as String?,
    feedbackId: j['reference_feedback_id'] as String?,
    announcementId: j['reference_announcement_id'] as String?,
    quickFeedbackRequestId: j['reference_quick_feedback_request_id'] as String?,
    recruitPostId: j['reference_recruit_post_id'] as String?,
    studyId: j['reference_study_id'] as String?,
    isRead: j['is_read'] as bool,
    createdAt: date(j['created_at']),
  );

  static RecruitPost recruitPost(Json j) => RecruitPost(
    id: j['id'] as String,
    title: j['title'] as String,
    description: j['description'] as String,
    field: RecruitField.values.firstWhere(
      (f) => f.rawValue == j['field'],
      orElse: () => .etc,
    ),
    meetingType:
        RecruitMeetingType.values.asNameMap()[j['meeting_type']] ?? .online,
    region: j['region'] as String?,
    schedule: j['schedule'] as String,
    startDate: date(j['start_date']),
    endDate: dateOrNull(j['end_date']),
    maxMembers: j['max_members'] as int,
    deadline: date(j['deadline']),
    requirement: j['requirement'] as String,
    contactMethod: j['contact_method'] as String,
    linkUrl: j['link_url'] as String?,
    studyId: j['study_id'] as String?,
    authorId: j['author_id'] as String,
    authorName: j['author_name'] as String,
    authorProfileUrl: j['author_profile_url'] as String?,
    status: RecruitStatus.values.asNameMap()[j['status']] ?? .closed,
    commentCount: j['comment_count'] as int,
    createdAt: date(j['created_at']),
    updatedAt: dateOrNull(j['updated_at']),
  );

  static RecruitComment recruitComment(Json j) => RecruitComment(
    id: j['id'] as String,
    postId: j['post_id'] as String,
    parentId: j['parent_id'] as String?,
    authorId: j['author_id'] as String,
    authorName: j['author_name'] as String,
    authorProfileUrl: j['author_profile_url'] as String?,
    content: j['content'] as String,
    createdAt: date(j['created_at']),
  );
}
