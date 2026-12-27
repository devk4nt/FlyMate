import 'package:equatable/equatable.dart';

enum RecruitStatus { recruiting, closed }

enum RecruitField {
  flightAttendant('flight_attendant', '승무원'),
  announcer('announcer', '아나운서'),
  generalInterview('general_interview', '일반 면접'),
  speech('speech', '스피치'),
  etc('etc', '기타');

  const RecruitField(this.rawValue, this.displayText);
  final String rawValue;
  final String displayText;
}

enum RecruitMeetingType {
  online('온라인'),
  offline('오프라인'),
  hybrid('온·오프라인');

  const RecruitMeetingType(this.displayText);
  final String displayText;

  bool get requiresRegion => this != online;
}

/// 스터디원 모집 글
class RecruitPost extends Equatable {
  const RecruitPost({
    required this.id,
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
    this.studyId,
    required this.authorId,
    required this.authorName,
    this.authorProfileUrl,
    required this.status,
    this.commentCount = 0,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final RecruitField field;
  final RecruitMeetingType meetingType;

  /// 활동 지역 (온라인 전용이면 null)
  final String? region;
  final String schedule;
  final DateTime startDate;

  /// 종료 예정일 (기간 미정이면 null)
  final DateTime? endDate;
  final int maxMembers;
  final DateTime deadline;
  final String requirement;
  final String contactMethod;
  final String? linkUrl;

  /// 모집 글에서 생성한 스터디. null이면 아직 스터디방을 만들지 않은 상태다.
  final String? studyId;
  final String authorId;
  final String authorName;
  final String? authorProfileUrl;
  final RecruitStatus status;
  final int commentCount;
  final DateTime createdAt;
  final DateTime? updatedAt;

  bool get isEdited => updatedAt != null;

  bool isRecruiting([DateTime? now]) =>
      status == RecruitStatus.recruiting &&
      !deadline.isBefore(now ?? DateTime.now());

  RecruitPost copyWith({String? studyId, int? commentCount}) => RecruitPost(
    id: id,
    title: title,
    description: description,
    field: field,
    meetingType: meetingType,
    region: region,
    schedule: schedule,
    startDate: startDate,
    endDate: endDate,
    maxMembers: maxMembers,
    deadline: deadline,
    requirement: requirement,
    contactMethod: contactMethod,
    linkUrl: linkUrl,
    studyId: studyId ?? this.studyId,
    authorId: authorId,
    authorName: authorName,
    authorProfileUrl: authorProfileUrl,
    status: status,
    commentCount: commentCount ?? this.commentCount,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    id,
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
    studyId,
    authorId,
    authorName,
    authorProfileUrl,
    status,
    commentCount,
    createdAt,
    updatedAt,
  ];
}

/// 모집 글 댓글 ([parentId]가 있으면 1단계 대댓글)
class RecruitComment extends Equatable {
  const RecruitComment({
    required this.id,
    required this.postId,
    this.parentId,
    required this.authorId,
    required this.authorName,
    this.authorProfileUrl,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String postId;
  final String? parentId;
  final String authorId;
  final String authorName;
  final String? authorProfileUrl;
  final String content;
  final DateTime createdAt;

  bool get isReply => parentId != null;

  @override
  List<Object?> get props => [
    id,
    postId,
    parentId,
    authorId,
    authorName,
    authorProfileUrl,
    content,
    createdAt,
  ];
}
