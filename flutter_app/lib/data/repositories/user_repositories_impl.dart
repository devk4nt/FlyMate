import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../core/app_constants.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../mappers.dart';
import '../services/storage_service.dart';
import '../supabase_support.dart';

class UserRepositoryImpl implements UserRepository {
  UserRepositoryImpl(this._client) : _storage = StorageService(_client);

  final SupabaseClient _client;
  final StorageService _storage;

  @override
  Future<User> updateProfile({required String name, Uint8List? profileImage}) =>
      guarded(() async {
        final userId = _client.requireUserId;
        final imageUrl = profileImage == null
            ? null
            : await _storage.uploadProfileImage(userId, profileImage);
        return Mappers.user(
          await _client
              .from(Tables.users)
              .update({'name': name, 'profile_image_url': ?imageUrl})
              .eq('id', userId)
              .select()
              .single(),
        );
      });

  @override
  Future<void> registerDeviceToken(
    String token, {
    required bool notificationsEnabled,
  }) => guarded(
    () => _client.from(Tables.deviceTokens).upsert({
      'user_id': _client.requireUserId,
      'fcm_token': token,
      'platform': Platform.isAndroid ? 'android' : 'ios',
      'notifications_enabled': notificationsEnabled,
    }, onConflict: 'fcm_token'),
  );

  @override
  Future<void> removeDeviceToken(String token) => guarded(
    () => _client.from(Tables.deviceTokens).delete().eq('fcm_token', token),
  );

  @override
  Future<void> updateNotificationSettings({required bool enabled}) => guarded(
    () => _client
        .from(Tables.users)
        .update({'notifications_enabled': enabled})
        .eq('id', _client.requireUserId),
  );

  @override
  Future<ActivityStats> fetchMyActivityStats() => guarded(
    () async => Mappers.activityStats(
      await _client.rpc<dynamic>('get_my_activity_stats').single(),
    ),
  );

  @override
  Future<ActivityStats> fetchActivityStats(String userId) => guarded(
    () async => Mappers.activityStats(
      await _client
          .rpc<dynamic>(
            'get_user_activity_stats',
            params: {'p_user_id': userId},
          )
          .single(),
    ),
  );

  @override
  Future<Set<String>> fetchVerifiedUserIds() => guarded(
    () async =>
        (await _client.rpc<List<dynamic>>('get_verified_user_ids'))
            .cast<String>()
            .toSet(),
  );
}

class NotificationRepositoryImpl implements NotificationRepository {
  const NotificationRepositoryImpl(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AppNotification>> fetchNotifications(
    String userId, {
    DateTime? cursor,
  }) => guarded(() async {
    var query = _client
        .from(Tables.notifications)
        .select()
        .eq('recipient_id', userId);
    if (cursor != null) {
      query = query.lt('created_at', cursor.toUtc().toIso8601String());
    }
    return Mappers.list(
      await query
          .order('created_at', ascending: false)
          .limit(AppConstants.defaultPageSize),
      Mappers.notification,
    );
  });

  @override
  Future<int> fetchUnreadCount(String userId) => guarded(
    () => _client
        .from(Tables.notifications)
        .count()
        .eq('recipient_id', userId)
        .eq('is_read', false),
  );

  @override
  Future<AppNotification?> fetchStartupAnnouncement() => guarded(
    () async => Mappers.list(
      await _client.rpc<List<dynamic>>('sync_startup_announcement'),
      Mappers.notification,
    ).firstOrNull,
  );

  @override
  Future<void> markAsRead(String id) => guarded(
    () => _client
        .from(Tables.notifications)
        .update({'is_read': true})
        .eq('id', id),
  );

  @override
  Future<void> markAllAsRead(String userId) => guarded(
    () => _client
        .from(Tables.notifications)
        .update({'is_read': true})
        .eq('recipient_id', userId)
        .eq('is_read', false),
  );

  @override
  Stream<AppNotification> observeNotifications(String userId) {
    late final StreamController<AppNotification> controller;
    RealtimeChannel? channel;
    controller = StreamController(
      onListen: () => channel = _client
          .channel('notifications:$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: Tables.notifications,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'recipient_id',
              value: userId,
            ),
            callback: (payload) {
              try {
                controller.add(Mappers.notification(payload.newRecord));
              } catch (e) {
                debugPrint('실시간 알림 디코딩 실패: $e');
              }
            },
          )
          .subscribe(),
      onCancel: () async {
        if (channel case final channel?) await _client.removeChannel(channel);
      },
    );
    return controller.stream;
  }
}

class ReportRepositoryImpl implements ReportRepository {
  const ReportRepositoryImpl(this._client);

  final SupabaseClient _client;

  @override
  Future<void> createReport({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? detail,
  }) => guarded(
    () => _client.from(Tables.reports).insert({
      'reporter_id': _client.requireUserId,
      'target_type': targetType.rawValue,
      'target_id': targetId,
      'reason': reason.name,
      'detail': detail,
    }),
  );

  @override
  Future<bool> checkAlreadyReported(ReportTargetType type, String targetId) =>
      guarded(() async {
        final rows = await _client
            .from(Tables.reports)
            .select('id')
            .eq('reporter_id', _client.requireUserId)
            .eq('target_type', type.rawValue)
            .eq('target_id', targetId)
            .limit(1);
        return rows.isNotEmpty;
      });
}

class BlockRepositoryImpl implements BlockRepository {
  const BlockRepositoryImpl(this._client);

  final SupabaseClient _client;

  @override
  Future<void> blockUser(String userId, {required String name}) => guarded(
    () => _client.from(Tables.blockedUsers).upsert({
      'blocker_id': _client.requireUserId,
      'blocked_id': userId,
      'blocked_name': name,
    }),
  );

  @override
  Future<void> unblockUser(String userId) => guarded(
    () => _client
        .from(Tables.blockedUsers)
        .delete()
        .eq('blocker_id', _client.requireUserId)
        .eq('blocked_id', userId),
  );

  @override
  Future<List<BlockedUser>> fetchBlockedUsers() => guarded(
    () async => Mappers.list(
      await _client
          .from(Tables.blockedUsers)
          .select()
          .order('created_at', ascending: false),
      Mappers.blockedUser,
    ),
  );
}
