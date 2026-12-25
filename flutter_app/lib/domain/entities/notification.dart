import 'package:equatable/equatable.dart';

enum NotificationType {
  feedbackOnMyVideo('feedback_on_my_video'),
  mentionedInFeedback('mentioned_in_feedback'),
  replyOnMyFeedback('reply_on_my_feedback'),
  mentionedInFeedbackComment('mentioned_in_feedback_comment'),
  announcement('announcement'),
  quickFeedbackReceived('quick_feedback_received'),
  quickFeedbackRequest('quick_feedback_request'),
  recruitPost('recruit_post'),
  joinRequest('join_request'),
  joinRequestApproved('join_request_approved'),
  joinRequestRejected('join_request_rejected'),
  newVideoInStudy('new_video_in_study'),
  feedbackReminder('feedback_reminder'),
  feedbackAcknowledged('feedback_acknowledged');

  const NotificationType(this.rawValue);
  final String rawValue;
}

class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.type,
    required this.title,
    required this.body,
    this.videoId,
    this.feedbackId,
    this.announcementId,
    this.quickFeedbackRequestId,
    this.recruitPostId,
    this.studyId,
    this.isRead = false,
    required this.createdAt,
  });

  final String id;
  final String recipientId;
  final NotificationType type;
  final String title;
  final String body;
  final String? videoId;
  final String? feedbackId;
  final String? announcementId;
  final String? quickFeedbackRequestId;
  final String? recruitPostId;
  final String? studyId;
  final bool isRead;
  final DateTime createdAt;

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    recipientId: recipientId,
    type: type,
    title: title,
    body: body,
    videoId: videoId,
    feedbackId: feedbackId,
    announcementId: announcementId,
    quickFeedbackRequestId: quickFeedbackRequestId,
    recruitPostId: recruitPostId,
    studyId: studyId,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
  );

  @override
  List<Object?> get props => [
    id,
    recipientId,
    type,
    title,
    body,
    videoId,
    feedbackId,
    announcementId,
    quickFeedbackRequestId,
    recruitPostId,
    studyId,
    isRead,
    createdAt,
  ];
}
