import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:uuid/uuid.dart';

import '../../core/app_constants.dart';
import '../../core/app_error.dart';
import '../../core/extensions.dart';
import '../../domain/entities/video.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../services/storage_service.dart';
import '../supabase_support.dart';

class VideoRepositoryImpl implements VideoRepository {
  VideoRepositoryImpl(this._client) : _storage = StorageService(_client);

  final SupabaseClient _client;
  final StorageService _storage;

  @override
  Future<List<Video>> fetchVideos(String studyId, {DateTime? cursor}) =>
      fetchFeedVideos([studyId], cursor: cursor);

  @override
  Future<List<Video>> fetchFeedVideos(
    List<String> studyIds, {
    DateTime? cursor,
  }) => guarded(() async {
    if (studyIds.isEmpty) return const [];
    var query = _client
        .from(Tables.videos)
        .select()
        .inFilter('study_id', studyIds);
    if (cursor != null) {
      query = query.lt('created_at', cursor.toUtc().toIso8601String());
    }
    return _withSignedUrls(
      await query
          .order('created_at', ascending: false)
          .limit(AppConstants.defaultPageSize),
    );
  });

  @override
  Future<List<Video>> fetchPendingFeedbackVideos(
    List<String> studyIds, {
    required String userId,
  }) => guarded(() async {
    if (studyIds.isEmpty) return const [];
    final (videos, feedbacks) = await (
      _client
          .from(Tables.videos)
          .select()
          .inFilter('study_id', studyIds)
          .neq('uploader_id', userId)
          .order('created_at', ascending: true)
          .limit(AppConstants.pendingFeedbackFetchLimit),
      _client.from(Tables.feedbacks).select('video_id').eq('author_id', userId),
    ).wait;
    final completed = {for (final f in feedbacks) f['video_id']};
    return _withSignedUrls([
      for (final v in videos)
        if (!completed.contains(v['id'])) v,
    ]);
  });

  @override
  Future<Video> fetchVideo(String id) => guarded(
    () async => (await _withSignedUrls([
      await _client.from(Tables.videos).select().eq('id', id).single(),
    ])).single,
  );

  @override
  Future<Video> uploadVideo({
    required String studyId,
    required String title,
    required VideoFile video,
    String? focusPoints,
    String? feedbackRequest,
    ProgressCallback? onProgress,
  }) => guarded(() async {
    final videoId = const Uuid().v4();
    final path = StoragePaths.video(studyId, videoId);
    onProgress?.call(0.1);
    await _storage.uploadVideo(path, video.file);
    onProgress?.call(0.7);
    try {
      final thumbnail = video.thumbnail;
      final thumbnailUrl = thumbnail == null
          ? null
          : await _storage.uploadThumbnail(
              StoragePaths.thumbnail(studyId, videoId),
              thumbnail,
            );
      onProgress?.call(0.9);
      final row = await _client
          .from(Tables.videos)
          .insert({
            'id': videoId,
            'study_id': studyId,
            'uploader_id': _client.requireUserId,
            'title': title,
            'video_url': path,
            'thumbnail_url': thumbnailUrl,
            'duration_seconds': video.duration.seconds,
            'focus_points': focusPoints,
            'feedback_request': feedbackRequest,
          })
          .select()
          .single();
      onProgress?.call(1);
      return (await _withSignedUrls([row])).single;
    } on PostgrestException {
      // 레코드를 못 만들면 올린 파일이 고아로 남는다
      await _storage.removeStudyVideos(studyId, [videoId]);
      rethrow;
    }
  });

  @override
  Future<void> deleteVideo(String id) => guarded(() async {
    final deleted = await _client
        .from(Tables.videos)
        .delete()
        .eq('id', id)
        .select('study_id');
    if (deleted.isEmpty) return;
    await _storage.removeStudyVideos(deleted.first['study_id'] as String, [id]);
  });

  /// private 버킷 영상의 재생용 서명 URL을 일괄 발급해 도메인 모델로 변환한다.
  Future<List<Video>> _withSignedUrls(List<Json> rows) async {
    if (rows.isEmpty) return const [];
    String path(Json r) =>
        StoragePaths.video(r['study_id'] as String, r['id'] as String);
    final urls = await _storage.signedVideoUrls(rows.map(path).toList());
    // 전건 실패는 스토리지 장애/권한 문제 — 빈 목록으로 위장하지 않는다
    if (urls.isEmpty) throw const NetworkError.invalidResponse();
    return [
      for (final row in rows)
        if (urls[path(row)] case final url?) Mappers.video(row, url),
    ];
  }
}
