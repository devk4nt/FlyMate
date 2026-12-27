import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../core/app_constants.dart';
import '../../domain/entities/study.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../services/storage_service.dart';
import '../supabase_support.dart';

class StudyRepositoryImpl implements StudyRepository {
  StudyRepositoryImpl(this._client) : _storage = StorageService(_client);

  final SupabaseClient _client;
  final StorageService _storage;

  @override
  Future<List<Study>> fetchMyStudies() => guarded(() async {
    final memberships = await _client
        .from(Tables.studyMembers)
        .select('study_id')
        .eq('user_id', _client.requireUserId);
    final ids = [for (final m in memberships) m['study_id'] as String];
    if (ids.isEmpty) return const [];

    final (studies, members) = await (
      _client
          .from(Tables.studies)
          .select()
          .inFilter('id', ids)
          .order('created_at', ascending: false),
      _client.from(Tables.studyMembers).select().inFilter('study_id', ids),
    ).wait;
    return [
      for (final study in studies)
        Mappers.study(study, [
          for (final m in members)
            if (m['study_id'] == study['id']) Mappers.studyMember(m),
        ]),
    ];
  });

  @override
  Future<Study> fetchStudy(String id) => guarded(() async {
    final (study, members) = await (
      _client.from(Tables.studies).select().eq('id', id).single(),
      _client.from(Tables.studyMembers).select().eq('study_id', id),
    ).wait;
    return Mappers.study(study, Mappers.list(members, Mappers.studyMember));
  });

  @override
  Future<Study> createStudy({
    required String name,
    required String description,
    required int maxMembers,
  }) => guarded(() async {
    final studyId = await _client.rpc<String>(
      'create_study_with_limits',
      params: {
        'p_name': name,
        'p_description': description,
        'p_max_members': maxMembers,
        'p_invite_code': _generateInviteCode(),
      },
    );
    return fetchStudy(studyId);
  });

  @override
  Future<JoinRequest> requestJoinByCode(String inviteCode) => guarded(
    () async => Mappers.joinRequest(
      await _client
          .rpc<dynamic>(
            'request_join_study',
            params: {'p_invite_code': inviteCode},
          )
          .single(),
    ),
  );

  @override
  Future<JoinRequest> requestJoinByPost(String recruitPostId) => guarded(
    () async => Mappers.joinRequest(
      await _client
          .rpc<dynamic>(
            'request_join_study_by_post',
            params: {'p_post_id': recruitPostId},
          )
          .single(),
    ),
  );

  @override
  Future<List<JoinRequest>> fetchPendingRequests(String studyId) => guarded(
    () async => Mappers.list(
      await _client
          .from(Tables.joinRequests)
          .select()
          .eq('study_id', studyId)
          .eq('status', 'pending')
          .order('created_at', ascending: true),
      Mappers.joinRequest,
    ),
  );

  @override
  Future<List<JoinRequest>> fetchMyJoinRequests() => guarded(
    // RLS는 방장에게 자기 스터디의 신청도 보여주므로 내 것만 명시적으로 필터한다
    () async => Mappers.list(
      await _client
          .from(Tables.joinRequests)
          .select()
          .eq('user_id', _client.requireUserId)
          .eq('status', 'pending')
          .order('created_at', ascending: false),
      Mappers.joinRequest,
    ),
  );

  @override
  Future<void> approveJoinRequest(String requestId) => guarded(
    () => _client.rpc<void>(
      'approve_join_request',
      params: {'p_request_id': requestId},
    ),
  );

  @override
  Future<void> rejectJoinRequest(String requestId) => guarded(
    () => _client.rpc<void>(
      'reject_join_request',
      params: {'p_request_id': requestId},
    ),
  );

  @override
  Future<void> cancelJoinRequest(String requestId) => guarded(
    () => _client.from(Tables.joinRequests).delete().eq('id', requestId),
  );

  @override
  Future<void> leaveStudy(String id) =>
      // 방장 탈퇴는 서버 트리거가 판정한다: 혼자면 스터디 삭제, 멤버가 있으면 거부
      removeMember(studyId: id, userId: _client.requireUserId);

  @override
  Future<void> deleteStudy(String id) =>
      guarded(() => _client.from(Tables.studies).delete().eq('id', id));

  @override
  Future<void> removeMember({
    required String studyId,
    required String userId,
  }) => guarded(() async {
    // 멤버 행을 지우기 전에 콘텐츠를 정리해야 권한 검사를 통과한다
    final deleted = await _client.rpc<List<dynamic>>(
      'remove_member_content_in_study',
      params: {'p_study_id': studyId, 'p_user_id': userId},
    );
    await _storage.removeStudyVideos(studyId, deleted.cast<String>());
    await _client
        .from(Tables.studyMembers)
        .delete()
        .eq('study_id', studyId)
        .eq('user_id', userId);
  });

  @override
  Future<void> transferOwnership({
    required String studyId,
    required String newOwnerId,
  }) => guarded(
    () => _client.rpc<void>(
      'transfer_study_ownership',
      params: {'p_study_id': studyId, 'p_new_owner_id': newOwnerId},
    ),
  );

  @override
  Future<void> updateNotice(String studyId, String? notice) =>
      _updateStudy(studyId, {
        'notice': notice,
        'notice_updated_at': notice == null
            ? null
            : DateTime.now().toUtc().toIso8601String(),
      });

  @override
  Future<void> updateDeadlines(
    String studyId, {
    required int? videoWeekday,
    required int? feedbackWeekday,
  }) => _updateStudy(studyId, {
    'video_deadline_weekday': videoWeekday,
    'feedback_deadline_weekday': feedbackWeekday,
  });

  /// RLS로 0행이 바뀌면 조용히 성공하므로 `select().single()`로 미반영을 에러로 드러낸다.
  Future<void> _updateStudy(String id, Json values) => guarded(
    () => _client
        .from(Tables.studies)
        .update(values)
        .eq('id', id)
        .select('id')
        .single(),
  );

  @override
  Future<MemberStats> fetchMemberStats({
    required String studyId,
    required String userId,
  }) => guarded(
    () async => Mappers.memberStats(
      await _client
          .rpc<dynamic>(
            'get_member_stats',
            params: {'p_study_id': studyId, 'p_user_id': userId},
          )
          .single(),
    ),
  );

  String _generateInviteCode() {
    const characters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return [
      for (var i = 0; i < AppConstants.inviteCodeLength; i++)
        characters[random.nextInt(characters.length)],
    ].join();
  }
}
