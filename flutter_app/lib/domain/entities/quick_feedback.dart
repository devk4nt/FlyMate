import 'package:equatable/equatable.dart';

enum QuickFeedbackFocusArea {
  expression('표정과 시선'),
  voice('목소리와 속도'),
  answer('답변 내용'),
  overall('전체적인 인상');

  const QuickFeedbackFocusArea(this.title);
  final String title;
}

enum QuickFeedbackRequestStatus { open, completed, expired, closed }

class QuickFeedbackRequest extends Equatable {
  const QuickFeedbackRequest({
    required this.id,
    required this.uploaderId,
    required this.uploaderName,
    this.uploaderProfileUrl,
    required this.title,
    this.videoUrl,
    this.thumbnailUrl,
    required this.duration,
    required this.focusArea,
    this.feedbackRequest,
    required this.status,
    required this.feedbackCount,
    required this.targetFeedbackCount,
    required this.expiresAt,
    required this.createdAt,
  });

  final String id;

  /// 풀 목록에서는 서버가 신원을 숨기므로 빈 문자열이다.
  final String uploaderId;
  final String uploaderName;
  final String? uploaderProfileUrl;
  final String title;
  final Uri? videoUrl;
  final String? thumbnailUrl;
  final Duration duration;
  final QuickFeedbackFocusArea focusArea;
  final String? feedbackRequest;
  final QuickFeedbackRequestStatus status;
  final int feedbackCount;
  final int targetFeedbackCount;
  final DateTime expiresAt;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
    id,
    uploaderId,
    uploaderName,
    uploaderProfileUrl,
    title,
    videoUrl,
    thumbnailUrl,
    duration,
    focusArea,
    feedbackRequest,
    status,
    feedbackCount,
    targetFeedbackCount,
    expiresAt,
    createdAt,
  ];
}

class QuickFeedbackReview extends Equatable {
  const QuickFeedbackReview({
    required this.id,
    required this.requestId,
    required this.reviewerId,
    required this.reviewerName,
    this.reviewerProfileUrl,
    required this.positiveText,
    required this.improvementText,
    required this.focusArea,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String reviewerId;
  final String reviewerName;
  final String? reviewerProfileUrl;
  final String positiveText;
  final String improvementText;
  final QuickFeedbackFocusArea focusArea;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
    id,
    requestId,
    reviewerId,
    reviewerName,
    reviewerProfileUrl,
    positiveText,
    improvementText,
    focusArea,
    createdAt,
  ];
}

class QuickFeedbackDashboard extends Equatable {
  const QuickFeedbackDashboard({
    this.myRequests = const [],
    this.availableRequests = const [],
    this.receivedReviews = const [],
  });

  final List<QuickFeedbackRequest> myRequests;
  final List<QuickFeedbackRequest> availableRequests;
  final List<QuickFeedbackReview> receivedReviews;

  QuickFeedbackRequest? get latestRequest => myRequests.firstOrNull;

  List<QuickFeedbackReview> reviewsFor(String requestId) =>
      receivedReviews.where((r) => r.requestId == requestId).toList();

  @override
  List<Object?> get props => [myRequests, availableRequests, receivedReviews];
}

class ClaimedQuickFeedback extends Equatable {
  const ClaimedQuickFeedback({
    required this.assignmentId,
    required this.request,
  });

  final String assignmentId;
  final QuickFeedbackRequest request;

  @override
  List<Object?> get props => [assignmentId, request];
}
