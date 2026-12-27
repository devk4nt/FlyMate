import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../core/app_constants.dart';
import '../../domain/entities/recruit.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../supabase_support.dart';

class RecruitRepositoryImpl implements RecruitRepository {
  const RecruitRepositoryImpl(this._client);

  final SupabaseClient _client;

  static String _iso(DateTime date) => date.toUtc().toIso8601String();

  @override
  Future<List<RecruitPost>> fetchPosts(
    RecruitPostFilter filter, {
    DateTime? cursor,
  }) => guarded(() async {
    var query = _client
        .from(Tables.recruitPosts)
        .select()
        .eq('is_hidden', false);
    if (filter.recruitingOnly) {
      query = query
          .eq('status', RecruitStatus.recruiting.name)
          .gte('deadline', _iso(DateTime.now()));
    }
    if (filter.field case final field?) {
      query = query.eq('field', field.rawValue);
    }
    if (filter.meetingType case final type?) {
      query = query.eq('meeting_type', type.name);
    }
    if (cursor != null) query = query.lt('created_at', _iso(cursor));
    return Mappers.list(
      await query
          .order('created_at', ascending: false)
          .limit(AppConstants.defaultPageSize),
      Mappers.recruitPost,
    );
  });

  @override
  Future<RecruitPost> fetchPost(String id) => guarded(
    () async => Mappers.recruitPost(
      await _client.from(Tables.recruitPosts).select().eq('id', id).single(),
    ),
  );

  @override
  Future<RecruitPost> createPost(RecruitPostDraft draft) => guarded(
    // author_name / author_profile_url은 서버 트리거가 채운다
    () async => Mappers.recruitPost(
      await _client
          .from(Tables.recruitPosts)
          .insert({..._payload(draft), 'author_id': _client.requireUserId})
          .select()
          .single(),
    ),
  );

  @override
  Future<RecruitPost> updatePost(String id, RecruitPostDraft draft) =>
      _update(id, _payload(draft));

  @override
  Future<RecruitPost> linkStudy({
    required String postId,
    required String studyId,
  }) => _update(postId, {'study_id': studyId});

  @override
  Future<RecruitPost> closePost(String id) =>
      _update(id, {'status': RecruitStatus.closed.name});

  @override
  Future<RecruitPost> reopenPost(String id, DateTime deadline) => _update(id, {
    'status': RecruitStatus.recruiting.name,
    'deadline': _iso(deadline),
  });

  Future<RecruitPost> _update(String id, Json values) => guarded(
    () async => Mappers.recruitPost(
      await _client
          .from(Tables.recruitPosts)
          .update(values)
          .eq('id', id)
          .select()
          .single(),
    ),
  );

  @override
  Future<void> deletePost(String id) =>
      guarded(() => _client.from(Tables.recruitPosts).delete().eq('id', id));

  @override
  Future<List<RecruitComment>> fetchComments(String postId) => guarded(
    () async => Mappers.list(
      await _client
          .from(Tables.recruitComments)
          .select()
          .eq('post_id', postId)
          .order('created_at', ascending: true),
      Mappers.recruitComment,
    ),
  );

  @override
  Future<RecruitComment> createComment({
    required String postId,
    String? parentId,
    required String content,
  }) => guarded(
    () async => Mappers.recruitComment(
      await _client
          .from(Tables.recruitComments)
          .insert({
            'post_id': postId,
            'parent_id': parentId,
            'author_id': _client.requireUserId,
            'content': content,
          })
          .select()
          .single(),
    ),
  );

  @override
  Future<void> deleteComment(String id) =>
      guarded(() => _client.from(Tables.recruitComments).delete().eq('id', id));

  Json _payload(RecruitPostDraft draft) => {
    'title': draft.title,
    'description': draft.description,
    'field': draft.field.rawValue,
    'meeting_type': draft.meetingType.name,
    'region': draft.region,
    'schedule': draft.schedule,
    'start_date': _iso(draft.startDate),
    'end_date': draft.endDate == null ? null : _iso(draft.endDate!),
    'max_members': draft.maxMembers,
    'deadline': _iso(draft.deadline),
    'requirement': draft.requirement,
    'contact_method': draft.contactMethod,
    'link_url': draft.linkUrl,
  };
}
