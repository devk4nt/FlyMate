import 'package:equatable/equatable.dart';

class Video extends Equatable {
  const Video({
    required this.id,
    required this.studyId,
    required this.uploaderId,
    required this.uploaderName,
    required this.title,
    required this.videoUrl,
    this.thumbnailUrl,
    required this.duration,
    this.feedbackCount = 0,
    this.focusPoints,
    this.feedbackRequest,
    required this.createdAt,
  });

  final String id;
  final String studyId;
  final String uploaderId;
  final String uploaderName;
  final String title;

  /// 조회 시점에 발급한 서명 URL
  final Uri videoUrl;
  final String? thumbnailUrl;
  final Duration duration;
  final int feedbackCount;
  final String? focusPoints;
  final String? feedbackRequest;
  final DateTime createdAt;

  Video copyWith({int? feedbackCount}) => Video(
    id: id,
    studyId: studyId,
    uploaderId: uploaderId,
    uploaderName: uploaderName,
    title: title,
    videoUrl: videoUrl,
    thumbnailUrl: thumbnailUrl,
    duration: duration,
    feedbackCount: feedbackCount ?? this.feedbackCount,
    focusPoints: focusPoints,
    feedbackRequest: feedbackRequest,
    createdAt: createdAt,
  );

  @override
  List<Object?> get props => [
    id,
    studyId,
    uploaderId,
    uploaderName,
    title,
    videoUrl,
    thumbnailUrl,
    duration,
    feedbackCount,
    focusPoints,
    feedbackRequest,
    createdAt,
  ];
}
