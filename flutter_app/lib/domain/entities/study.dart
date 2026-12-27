import 'package:equatable/equatable.dart';

enum MemberRole { owner, member }

class Study extends Equatable {
  const Study({
    required this.id,
    required this.name,
    required this.description,
    required this.ownerId,
    required this.inviteCode,
    required this.maxMembers,
    required this.members,
    required this.createdAt,
    this.notice,
    this.noticeUpdatedAt,
    this.videoDeadlineWeekday,
    this.feedbackDeadlineWeekday,
  });

  final String id;
  final String name;
  final String description;
  final String ownerId;
  final String inviteCode;
  final int maxMembers;
  final List<StudyMember> members;
  final DateTime createdAt;
  final String? notice;
  final DateTime? noticeUpdatedAt;

  /// 주간 영상 마감 요일. 0=일 ~ 6=토 (Postgres DOW와 동일), null이면 리마인더 없음
  final int? videoDeadlineWeekday;

  /// 주간 피드백 마감 요일. 인코딩은 [videoDeadlineWeekday]와 동일
  final int? feedbackDeadlineWeekday;

  bool get isFull => members.length >= maxMembers;
  int get memberCount => members.length;
  bool isOwner(String userId) => ownerId == userId;

  Study copyWith({
    String? ownerId,
    List<StudyMember>? members,
    String? Function()? notice,
    DateTime? Function()? noticeUpdatedAt,
    int? Function()? videoDeadlineWeekday,
    int? Function()? feedbackDeadlineWeekday,
  }) => Study(
    id: id,
    name: name,
    description: description,
    ownerId: ownerId ?? this.ownerId,
    inviteCode: inviteCode,
    maxMembers: maxMembers,
    members: members ?? this.members,
    createdAt: createdAt,
    notice: notice == null ? this.notice : notice(),
    noticeUpdatedAt: noticeUpdatedAt == null
        ? this.noticeUpdatedAt
        : noticeUpdatedAt(),
    videoDeadlineWeekday: videoDeadlineWeekday == null
        ? this.videoDeadlineWeekday
        : videoDeadlineWeekday(),
    feedbackDeadlineWeekday: feedbackDeadlineWeekday == null
        ? this.feedbackDeadlineWeekday
        : feedbackDeadlineWeekday(),
  );

  @override
  List<Object?> get props => [
    id,
    name,
    description,
    ownerId,
    inviteCode,
    maxMembers,
    members,
    createdAt,
    notice,
    noticeUpdatedAt,
    videoDeadlineWeekday,
    feedbackDeadlineWeekday,
  ];
}

class StudyMember extends Equatable {
  const StudyMember({
    required this.id,
    required this.userId,
    required this.userName,
    this.profileImageUrl,
    required this.role,
    required this.joinedAt,
  });

  final String id;
  final String userId;
  final String userName;
  final String? profileImageUrl;
  final MemberRole role;
  final DateTime joinedAt;

  StudyMember copyWith({MemberRole? role}) => StudyMember(
    id: id,
    userId: userId,
    userName: userName,
    profileImageUrl: profileImageUrl,
    role: role ?? this.role,
    joinedAt: joinedAt,
  );

  @override
  List<Object?> get props => [
    id,
    userId,
    userName,
    profileImageUrl,
    role,
    joinedAt,
  ];
}

class MemberStats extends Equatable {
  const MemberStats({
    required this.userId,
    required this.studyId,
    required this.feedbackGivenCount,
    required this.feedbackReceivedCount,
    required this.videosUploadedCount,
    required this.joinedAt,
  });

  final String userId;
  final String studyId;
  final int feedbackGivenCount;
  final int feedbackReceivedCount;
  final int videosUploadedCount;
  final DateTime joinedAt;

  @override
  List<Object?> get props => [
    userId,
    studyId,
    feedbackGivenCount,
    feedbackReceivedCount,
    videosUploadedCount,
    joinedAt,
  ];
}

enum JoinRequestStatus { pending, approved, rejected }

class JoinRequest extends Equatable {
  const JoinRequest({
    required this.id,
    required this.studyId,
    required this.studyName,
    required this.userId,
    required this.userName,
    this.profileImageUrl,
    required this.status,
    required this.createdAt,
    this.respondedAt,
  });

  final String id;
  final String studyId;
  final String studyName;
  final String userId;
  final String userName;
  final String? profileImageUrl;
  final JoinRequestStatus status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  @override
  List<Object?> get props => [
    id,
    studyId,
    studyName,
    userId,
    userName,
    profileImageUrl,
    status,
    createdAt,
    respondedAt,
  ];
}
