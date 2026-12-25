import 'package:equatable/equatable.dart';

class Feedback extends Equatable {
  const Feedback({
    required this.id,
    required this.videoId,
    required this.studyId,
    required this.authorId,
    required this.authorName,
    this.authorProfileUrl,
    required this.content,
    required this.timestamp,
    required this.createdAt,
    this.mentionedUserIds = const [],
    this.commentCount = 0,
    this.acknowledgedAt,
  });

  final String id;
  final String videoId;
  final String studyId;
  final String authorId;
  final String authorName;
  final String? authorProfileUrl;
  final String content;

  /// 영상 내 피드백 구간
  final Duration timestamp;
  final DateTime createdAt;
  final List<String> mentionedUserIds;
  final int commentCount;

  /// 영상 주인이 이 피드백을 확인했다고 표시한 시각
  final DateTime? acknowledgedAt;

  bool get isAcknowledged => acknowledgedAt != null;

  Feedback copyWith({
    String? content,
    int? commentCount,
    DateTime? Function()? acknowledgedAt,
  }) => Feedback(
    id: id,
    videoId: videoId,
    studyId: studyId,
    authorId: authorId,
    authorName: authorName,
    authorProfileUrl: authorProfileUrl,
    content: content ?? this.content,
    timestamp: timestamp,
    createdAt: createdAt,
    mentionedUserIds: mentionedUserIds,
    commentCount: commentCount ?? this.commentCount,
    acknowledgedAt: acknowledgedAt == null
        ? this.acknowledgedAt
        : acknowledgedAt(),
  );

  @override
  List<Object?> get props => [
    id,
    videoId,
    studyId,
    authorId,
    authorName,
    authorProfileUrl,
    content,
    timestamp,
    createdAt,
    mentionedUserIds,
    commentCount,
    acknowledgedAt,
  ];
}

class FeedbackComment extends Equatable {
  const FeedbackComment({
    required this.id,
    required this.feedbackId,
    required this.studyId,
    required this.authorId,
    required this.authorName,
    this.authorProfileUrl,
    required this.content,
    this.mentionedUserIds = const [],
    required this.createdAt,
  });

  final String id;
  final String feedbackId;
  final String studyId;
  final String authorId;
  final String authorName;
  final String? authorProfileUrl;
  final String content;
  final List<String> mentionedUserIds;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
    id,
    feedbackId,
    studyId,
    authorId,
    authorName,
    authorProfileUrl,
    content,
    mentionedUserIds,
    createdAt,
  ];
}
