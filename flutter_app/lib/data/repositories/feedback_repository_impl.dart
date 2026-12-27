import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../core/app_constants.dart';
import '../../core/app_error.dart';
import '../../core/extensions.dart';
import '../../domain/entities/feedback.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../supabase_support.dart';

class FeedbackRepositoryImpl implements FeedbackRepository {
  const FeedbackRepositoryImpl(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Feedback>> fetchFeedbacks(String videoId) => guarded(
    () async => Mappers.list(
      await _client
          .from(Tables.feedbacks)
          .select()
          .eq('video_id', videoId)
          .order('timestamp_seconds', ascending: true),
      Mappers.feedback,
    ),
  );

  @override
  Future<Feedback> createFeedback({
    required String videoId,
    required String content,
    required Duration timestamp,
    List<String> mentionedUserIds = const [],
  }) => guarded(
    () async => Mappers.feedback(
      await _client
          .from(Tables.feedbacks)
          .insert({
            'video_id': videoId,
            'author_id': _client.requireUserId,
            'content': content,
            'timestamp_seconds': timestamp.seconds,
            'mentioned_user_ids': mentionedUserIds,
          })
          .select()
          .single(),
    ),
  );

  @override
  Future<List<Feedback>> fetchReceived(String userId, {DateTime? cursor}) =>
      _fetchPage(
        _client
            .from(Tables.feedbacks)
            .select('*, videos!inner(uploader_id)')
            .eq('videos.uploader_id', userId),
        cursor,
      );

  @override
  Future<List<Feedback>> fetchGiven(String userId, {DateTime? cursor}) =>
      _fetchPage(
        _client.from(Tables.feedbacks).select().eq('author_id', userId),
        cursor,
      );

  Future<List<Feedback>> _fetchPage(
    PostgrestFilterBuilder<List<Json>> query,
    DateTime? cursor,
  ) => guarded(() async {
    final filtered = cursor == null
        ? query
        : query.lt('created_at', cursor.toUtc().toIso8601String());
    return Mappers.list(
      await filtered
          .order('created_at', ascending: false)
          .limit(AppConstants.defaultPageSize),
      Mappers.feedback,
    );
  });

  @override
  Stream<List<Feedback>> observeFeedbacks(String videoId) {
    late final StreamController<List<Feedback>> controller;
    RealtimeChannel? channel;

    Future<void> refetch() async {
      try {
        // 변경 이벤트를 부분 반영하지 않고 전체를 다시 조회해 일관성을 지킨다
        final feedbacks = await fetchFeedbacks(videoId);
        if (!controller.isClosed) controller.add(feedbacks);
      } catch (e) {
        debugPrint('실시간 피드백 재조회 실패: $e');
      }
    }

    controller = StreamController(
      onListen: () => channel = _client
          .channel('feedbacks:$videoId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: Tables.feedbacks,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'video_id',
              value: videoId,
            ),
            callback: (_) => unawaited(refetch()),
          )
          .subscribe(),
      onCancel: () async {
        if (channel case final channel?) await _client.removeChannel(channel);
      },
    );
    return controller.stream;
  }

  @override
  Future<Feedback> updateFeedback(String id, String content) => guarded(
    () async => Mappers.feedback(
      await _client
          .from(Tables.feedbacks)
          .update({'content': content})
          .eq('id', id)
          .select()
          .single(),
    ),
  );

  @override
  Future<Feedback> acknowledgeFeedback(
    String id, {
    required bool acknowledged,
  }) => guarded(() async {
    // 권한 검사와 알림 발송을 함께 하는 SECURITY DEFINER 함수
    final rows = await _client.rpc<List<dynamic>>(
      'acknowledge_feedback',
      params: {'p_feedback_id': id, 'p_acknowledged': acknowledged},
    );
    if (rows.isEmpty) throw const BusinessError(BusinessErrorType.notFound);
    return Mappers.feedback(rows.first as Json);
  });

  @override
  Future<void> deleteFeedback(String id) =>
      guarded(() => _client.from(Tables.feedbacks).delete().eq('id', id));
}

class FeedbackCommentRepositoryImpl implements FeedbackCommentRepository {
  const FeedbackCommentRepositoryImpl(this._client);

  final SupabaseClient _client;

  @override
  Future<List<FeedbackComment>> fetchComments(String feedbackId) => guarded(
    () async => Mappers.list(
      await _client
          .from(Tables.feedbackComments)
          .select()
          .eq('feedback_id', feedbackId)
          .order('created_at', ascending: false),
      Mappers.feedbackComment,
    ),
  );

  @override
  Future<Map<String, FeedbackComment>> fetchLatestComments(
    List<String> feedbackIds,
  ) => guarded(() async {
    if (feedbackIds.isEmpty) return const {};
    final rows = await _client.rpc<List<dynamic>>(
      'fetch_latest_feedback_comments',
      params: {'p_feedback_ids': feedbackIds},
    );
    return {
      for (final comment in Mappers.list(rows, Mappers.feedbackComment))
        comment.feedbackId: comment,
    };
  });

  @override
  Future<FeedbackComment> createComment({
    required String feedbackId,
    required String content,
    List<String> mentionedUserIds = const [],
  }) => guarded(() async {
    final feedback = await _client
        .from(Tables.feedbacks)
        .select('study_id')
        .eq('id', feedbackId)
        .single();
    // author_name / author_profile_url은 서버 트리거가 채운다
    return Mappers.feedbackComment(
      await _client
          .from(Tables.feedbackComments)
          .insert({
            'feedback_id': feedbackId,
            'study_id': feedback['study_id'],
            'author_id': _client.requireUserId,
            'content': content,
            'mentioned_user_ids': mentionedUserIds,
          })
          .select()
          .single(),
    );
  });

  @override
  Future<void> deleteComment(String id) => guarded(
    () => _client.from(Tables.feedbackComments).delete().eq('id', id),
  );
}
