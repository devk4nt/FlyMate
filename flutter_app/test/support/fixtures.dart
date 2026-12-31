import 'package:flymate/domain/entities/feedback.dart';
import 'package:flymate/domain/entities/notification.dart';
import 'package:flymate/domain/entities/quick_feedback.dart';
import 'package:flymate/domain/entities/recruit.dart';
import 'package:flymate/domain/entities/study.dart';
import 'package:flymate/domain/entities/user.dart';
import 'package:flymate/domain/entities/video.dart';

final now = DateTime.now();
const meId = '00000000-0000-0000-0000-000000000001';
const otherId = '00000000-0000-0000-0000-000000000002';
const studyId = '00000000-0000-0000-0000-000000000010';

User makeUser({String id = meId, String name = '김지원'}) => User(
  id: id,
  email: 'me@example.com',
  name: name,
  provider: AuthProvider.kakao,
  createdAt: now,
);

StudyMember makeMember(
  String userId,
  String name, {
  MemberRole role = MemberRole.member,
}) => StudyMember(
  id: 'member-$userId',
  userId: userId,
  userName: name,
  role: role,
  joinedAt: now,
);

Study makeStudy({
  String id = studyId,
  String ownerId = meId,
  String? notice = '이번 주는 자기소개 영상을 올려주세요.',
  List<StudyMember>? members,
}) => Study(
  id: id,
  name: '국내 항공사 영상면접반',
  description: '매주 한 편씩 올리고 서로 피드백해요.',
  ownerId: ownerId,
  inviteCode: 'ABC123',
  maxMembers: 8,
  members:
      members ??
      [
        makeMember(ownerId, '김지원', role: MemberRole.owner),
        makeMember(ownerId == meId ? otherId : meId, '박서준'),
      ],
  createdAt: now,
  notice: notice,
  noticeUpdatedAt: now,
);

Video makeVideo({
  String id = 'video-1',
  String uploaderId = otherId,
  String title = '지원 동기 답변 연습',
}) => Video(
  id: id,
  studyId: studyId,
  uploaderId: uploaderId,
  uploaderName: '박서준',
  title: title,
  videoUrl: Uri.parse('https://example.com/$id.mp4'),
  duration: const Duration(seconds: 83),
  feedbackCount: 2,
  focusPoints: '시선 처리를 봐주세요',
  createdAt: now.subtract(const Duration(hours: 3)),
);

Feedback makeFeedback({String id = 'feedback-1', String authorId = otherId}) =>
    Feedback(
      id: id,
      videoId: 'video-1',
      studyId: studyId,
      authorId: authorId,
      authorName: '박서준',
      content: '첫 문장에서 시선이 살짝 내려가요. 카메라 렌즈를 보면 더 좋아질 거예요.',
      timestamp: const Duration(seconds: 12),
      createdAt: now.subtract(const Duration(minutes: 20)),
    );

RecruitPost makePost({
  String id = 'post-1',
  String authorId = otherId,
  String? studyId,
  RecruitStatus status = RecruitStatus.recruiting,
}) => RecruitPost(
  id: id,
  title: '외항사 영상면접 스터디원 모집',
  description: '매주 영상을 올리고 서로 피드백하는 스터디입니다.',
  field: RecruitField.flightAttendant,
  meetingType: RecruitMeetingType.hybrid,
  region: '서울',
  schedule: '매주 화·목 20시',
  startDate: now.add(const Duration(days: 10)),
  maxMembers: 4,
  deadline: now.add(const Duration(days: 7)),
  requirement: '주 1회 영상 업로드',
  contactMethod: '댓글로 문의해주세요',
  linkUrl: 'https://open.kakao.com/o/test',
  studyId: studyId,
  authorId: authorId,
  authorName: '이하늘',
  status: status,
  commentCount: 1,
  createdAt: now.subtract(const Duration(hours: 1)),
);

RecruitComment makeRecruitComment({
  String id = 'comment-1',
  String? parentId,
  String authorId = 'user-3',
  String content = '참여하고 싶어요!',
}) => RecruitComment(
  id: id,
  postId: 'post-1',
  parentId: parentId,
  authorId: authorId,
  authorName: '최민아',
  content: content,
  createdAt: now,
);

QuickFeedbackRequest makeRequest({String id = 'request-1'}) =>
    QuickFeedbackRequest(
      id: id,
      uploaderId: meId,
      uploaderName: '김지원',
      title: '1분 자기소개',
      duration: const Duration(seconds: 58),
      focusArea: QuickFeedbackFocusArea.expression,
      status: QuickFeedbackRequestStatus.open,
      feedbackCount: 1,
      targetFeedbackCount: 3,
      expiresAt: now.add(const Duration(hours: 30)),
      createdAt: now,
    );

AppNotification makeNotification({
  String id = 'notification-1',
  NotificationType type = NotificationType.feedbackOnMyVideo,
  bool isRead = false,
}) => AppNotification(
  id: id,
  recipientId: meId,
  type: type,
  title: '새 피드백이 도착했어요',
  body: '박서준님이 피드백을 남겼습니다.',
  videoId: 'video-1',
  isRead: isRead,
  createdAt: now,
);
