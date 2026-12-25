import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/repositories/repositories.dart';
import '../../services/analytics.dart';
import '../../services/video_processor.dart';

/// 업로드 대상
sealed class UploadDestination extends Equatable {
  const UploadDestination();

  Duration get maximumDuration;

  @override
  List<Object?> get props => const [];
}

final class StudyUpload extends UploadDestination {
  const StudyUpload(this.studyId);
  final String studyId;

  @override
  Duration get maximumDuration => AppConstants.maxVideoDuration;

  @override
  List<Object?> get props => [studyId];
}

final class QuickFeedbackUpload extends UploadDestination {
  const QuickFeedbackUpload();

  @override
  Duration get maximumDuration => AppConstants.maxQuickFeedbackVideoDuration;
}

sealed class VideoUploadEvent {
  const VideoUploadEvent();
}

final class UploadFormChanged extends VideoUploadEvent {
  const UploadFormChanged({
    this.title,
    this.focusPoints,
    this.feedbackRequest,
    this.focusArea,
  });
  final String? title;
  final String? focusPoints;
  final String? feedbackRequest;
  final QuickFeedbackFocusArea? focusArea;
}

/// 고른 영상을 압축한다. 최대 길이를 넘으면 [start]부터 잘라낸다.
final class VideoPicked extends VideoUploadEvent {
  const VideoPicked(this.path, {this.start = Duration.zero});
  final String path;
  final Duration start;
}

final class UploadSubmitted extends VideoUploadEvent {
  const UploadSubmitted();
}

enum UploadStatus { editing, processing, uploading, completed }

class VideoUploadState extends Equatable {
  const VideoUploadState({
    required this.destination,
    this.title = '',
    this.focusPoints = '',
    this.feedbackRequest = '',
    this.focusArea = QuickFeedbackFocusArea.overall,
    this.video,
    this.progress = 0,
    this.status = UploadStatus.editing,
    this.error,
  });

  final UploadDestination destination;
  final String title;
  final String focusPoints;
  final String feedbackRequest;
  final QuickFeedbackFocusArea focusArea;
  final VideoFile? video;
  final double progress;
  final UploadStatus status;
  final AppError? error;

  bool get isQuickFeedback => destination is QuickFeedbackUpload;
  bool get isValid => !title.isBlank && video != null;

  VideoUploadState copyWith({
    String? title,
    String? focusPoints,
    String? feedbackRequest,
    QuickFeedbackFocusArea? focusArea,
    VideoFile? Function()? video,
    double? progress,
    UploadStatus? status,
    AppError? Function()? error,
  }) => VideoUploadState(
    destination: destination,
    title: title ?? this.title,
    focusPoints: focusPoints ?? this.focusPoints,
    feedbackRequest: feedbackRequest ?? this.feedbackRequest,
    focusArea: focusArea ?? this.focusArea,
    video: video == null ? this.video : video(),
    progress: progress ?? this.progress,
    status: status ?? this.status,
    error: error == null ? this.error : error(),
  );

  @override
  List<Object?> get props => [
    destination,
    title,
    focusPoints,
    feedbackRequest,
    focusArea,
    video,
    progress,
    status,
    error,
  ];
}

class VideoUploadBloc extends Bloc<VideoUploadEvent, VideoUploadState> {
  VideoUploadBloc({
    required UploadDestination destination,
    required this._videos,
    required this._quickFeedback,
    required this._processor,
    required this._analytics,
  }) : super(VideoUploadState(destination: destination)) {
    on<UploadFormChanged>(
      (event, emit) => emit(
        state.copyWith(
          title: event.title,
          focusPoints: event.focusPoints,
          feedbackRequest: event.feedbackRequest,
          focusArea: event.focusArea,
        ),
      ),
    );
    on<VideoPicked>(_onVideoPicked);
    on<UploadSubmitted>(_onSubmitted);
  }

  final VideoRepository _videos;
  final QuickFeedbackRepository _quickFeedback;
  final VideoProcessor _processor;
  final Analytics _analytics;

  Future<void> _onVideoPicked(
    VideoPicked event,
    Emitter<VideoUploadState> emit,
  ) async {
    emit(
      state.copyWith(
        status: UploadStatus.processing,
        video: () => null,
        error: () => null,
      ),
    );
    try {
      final maximum = state.destination.maximumDuration;
      final video = await _processor.process(
        event.path,
        start: event.start,
        maximumDuration: maximum,
      );
      // 자르기를 지원하지 못한 기기에서도 서버 제한을 넘는 영상이 올라가지 않게 한 번 더 확인한다
      if (video.duration > maximum) {
        throw BusinessError(
          state.isQuickFeedback
              ? BusinessErrorType.quickFeedbackVideoTooLong
              : BusinessErrorType.videoTooLong,
        );
      }
      if (await video.file.length() > AppConstants.maxVideoFileSizeBytes) {
        throw const BusinessError(BusinessErrorType.videoTooLarge);
      }
      emit(state.copyWith(status: UploadStatus.editing, video: () => video));
    } catch (e) {
      emit(
        state.copyWith(
          status: UploadStatus.editing,
          error: () => AppError.from(e),
        ),
      );
    }
  }

  Future<void> _onSubmitted(
    UploadSubmitted event,
    Emitter<VideoUploadState> emit,
  ) async {
    final video = state.video;
    if (!state.isValid ||
        video == null ||
        state.status != UploadStatus.editing) {
      return;
    }
    emit(
      state.copyWith(
        status: UploadStatus.uploading,
        progress: 0,
        error: () => null,
      ),
    );
    void onProgress(double value) => emit(state.copyWith(progress: value));
    try {
      switch (state.destination) {
        case StudyUpload(:final studyId):
          await _videos.uploadVideo(
            studyId: studyId,
            title: state.title.trim(),
            video: video,
            focusPoints: state.focusPoints.nonBlankOrNull,
            feedbackRequest: state.feedbackRequest.nonBlankOrNull,
            onProgress: onProgress,
          );
        case QuickFeedbackUpload():
          await _quickFeedback.upload(
            title: state.title.trim(),
            video: video,
            focusArea: state.focusArea,
            feedbackRequest: state.feedbackRequest.nonBlankOrNull,
            onProgress: onProgress,
          );
      }
      _analytics.track(AnalyticsEvents.videoUploaded, {
        'kind': state.isQuickFeedback ? 'quick_feedback' : 'study',
      });
      emit(state.copyWith(status: UploadStatus.completed));
    } catch (e) {
      emit(
        state.copyWith(
          status: UploadStatus.editing,
          error: () => AppError.from(e),
        ),
      );
    }
  }
}
