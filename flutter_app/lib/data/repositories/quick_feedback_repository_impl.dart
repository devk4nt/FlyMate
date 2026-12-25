import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:uuid/uuid.dart';

import '../../core/extensions.dart';
import '../../domain/entities/quick_feedback.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../services/storage_service.dart';
import '../supabase_support.dart';

class QuickFeedbackRepositoryImpl implements QuickFeedbackRepository {
  QuickFeedbackRepositoryImpl(this._client)
    : _storage = StorageService(_client);

  final SupabaseClient _client;
  final StorageService _storage;

  @override
  Future<QuickFeedbackDashboard> fetchDashboard() => guarded(() async {
    // 만료·완료 상태를 먼저 정리한 뒤 조회해야 목록이 최신이다
    await _client.rpc<void>('reconcile_quick_feedback_requests');
    final (mine, available) = await (
      _client
          .from(Tables.quickFeedbackRequests)
          .select()
          .eq('uploader_id', _client.requireUserId)
          .order('created_at', ascending: false),
      _client.rpc<List<dynamic>>('list_available_quick_feedback_requests'),
    ).wait;

    final urls = await _storage.signedVideoUrls([
      for (final r in mine) r['video_path'] as String,
    ]);
    final reviews = mine.isEmpty
        ? const <Json>[]
        : await _client
              .from(Tables.quickFeedbackReviews)
              .select()
              .inFilter('request_id', [for (final r in mine) r['id'] as String])
              .order('created_at', ascending: false);

    return QuickFeedbackDashboard(
      myRequests: [
        for (final r in mine)
          Mappers.quickFeedbackRequest(r, videoUrl: urls[r['video_path']]),
      ],
      availableRequests: Mappers.list(
        available,
        Mappers.availableQuickFeedbackRequest,
      ),
      receivedReviews: Mappers.list(reviews, Mappers.quickFeedbackReview),
    );
  });

  @override
  Future<QuickFeedbackRequest> upload({
    required String title,
    required VideoFile video,
    required QuickFeedbackFocusArea focusArea,
    String? feedbackRequest,
    ProgressCallback? onProgress,
  }) => guarded(() async {
    final userId = _client.requireUserId;
    final requestId = const Uuid().v4();
    final videoPath = StoragePaths.quickVideo(userId, requestId);
    final thumbnailPath = StoragePaths.quickThumbnail(userId, requestId);

    onProgress?.call(0.1);
    await _storage.uploadVideo(videoPath, video.file);
    String? thumbnailUrl;
    if (video.thumbnail case final thumbnail?) {
      try {
        thumbnailUrl = await _storage.uploadThumbnail(thumbnailPath, thumbnail);
      } on StorageException {
        // 썸네일은 부가 정보라 실패해도 요청은 등록한다
      }
    }
    onProgress?.call(0.8);
    try {
      final row = await _client
          .rpc<dynamic>(
            'create_quick_feedback_request',
            params: {
              'p_id': requestId,
              'p_title': title,
              'p_video_path': videoPath,
              'p_thumbnail_url': thumbnailUrl,
              'p_duration_seconds': video.duration.seconds,
              'p_focus_area': focusArea.name,
              'p_feedback_request': feedbackRequest,
            },
          )
          .single();
      onProgress?.call(1);
      return Mappers.quickFeedbackRequest(row);
    } catch (_) {
      await _storage.removeFiles(
        videos: [videoPath],
        thumbnails: [thumbnailPath],
      );
      rethrow;
    }
  });

  @override
  Future<ClaimedQuickFeedback> claim(String requestId) => guarded(() async {
    final row = await _client
        .rpc<dynamic>(
          'claim_quick_feedback_request',
          params: {'p_request_id': requestId},
        )
        .single();
    final url = await _storage.signedVideoUrl(row['video_path'] as String);
    return ClaimedQuickFeedback(
      assignmentId: row['assignment_id'] as String,
      request: Mappers.quickFeedbackRequest(row, videoUrl: url),
    );
  });

  @override
  Future<void> cancelAssignment(String assignmentId) => guarded(
    () => _client.rpc<void>(
      'cancel_quick_feedback_assignment',
      params: {'p_assignment_id': assignmentId},
    ),
  );

  @override
  Future<QuickFeedbackReview> submitReview({
    required String assignmentId,
    required String positiveText,
    required String improvementText,
    required QuickFeedbackFocusArea focusArea,
  }) => guarded(
    () async => Mappers.quickFeedbackReview(
      await _client
          .rpc<dynamic>(
            'submit_quick_feedback_review',
            params: {
              'p_assignment_id': assignmentId,
              'p_positive_text': positiveText,
              'p_improvement_text': improvementText,
              'p_focus_area': focusArea.name,
            },
          )
          .single(),
    ),
  );

  @override
  Future<void> closeRequest(String requestId) => guarded(
    () => _client.rpc<void>(
      'close_quick_feedback_request',
      params: {'p_request_id': requestId},
    ),
  );
}
