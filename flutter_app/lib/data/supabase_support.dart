import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../core/app_error.dart';

abstract final class Tables {
  static const users = 'users';
  static const studies = 'studies';
  static const studyMembers = 'study_members';
  static const videos = 'videos';
  static const feedbacks = 'feedbacks';
  static const reports = 'reports';
  static const notifications = 'notifications';
  static const joinRequests = 'study_join_requests';
  static const deviceTokens = 'device_tokens';
  static const feedbackComments = 'feedback_comments';
  static const recruitPosts = 'recruit_posts';
  static const recruitComments = 'recruit_comments';
  static const blockedUsers = 'blocked_users';
  static const quickFeedbackRequests = 'quick_feedback_requests';
  static const quickFeedbackReviews = 'quick_feedback_reviews';
}

typedef Json = Map<String, dynamic>;

extension SupabaseClientX on SupabaseClient {
  /// 로그인한 사용자의 ID. 세션이 없으면 [BusinessErrorType.unauthorized]를 던진다.
  String get requireUserId =>
      auth.currentUser?.id ??
      (throw const BusinessError(BusinessErrorType.unauthorized));
}

/// 서버 함수가 `RAISE EXCEPTION`으로 돌려주는 코드 → 비즈니스 에러.
/// 앞에서부터 부분 문자열로 비교하므로 순서를 유지한다.
const _rpcErrors = <String, BusinessErrorType>{
  'INVALID_INVITE_CODE': .invalidInviteCode,
  'ALREADY_REQUESTED': .alreadyRequested,
  'REQUEST_NOT_FOUND': .requestNotFound,
  'REQUEST_ALREADY_HANDLED': .requestAlreadyHandled,
  'ALREADY_MEMBER': .alreadyJoined,
  'STUDY_FULL': .studyFull,
  'MAX_OWNED_STUDIES_REACHED': .maxOwnedStudiesReached,
  'MAX_JOINED_STUDIES_REACHED': .maxJoinedStudiesReached,
  'OWNER_MUST_TRANSFER_BEFORE_LEAVE': .ownerMustTransferBeforeLeave,
  'STUDY_NOT_LINKED': .studyNotLinked,
  'RECRUIT_CLOSED': .recruitClosed,
  'UNAUTHORIZED': .unauthorized,
  'ACTIVE_QUICK_FEEDBACK_EXISTS': .activeQuickFeedbackExists,
  'QUICK_FEEDBACK_EXPIRED': .quickFeedbackExpired,
  'QUICK_FEEDBACK_UNAVAILABLE': .quickFeedbackUnavailable,
  'USERS_NAME_LOWER_KEY': .nameAlreadyTaken,
};

/// Supabase 예외를 [AppError]로 변환한다.
AppError mapSupabaseError(Object error) {
  if (error is AppError) return error;
  final message = switch (error) {
    PostgrestException(:final message) => message,
    AuthRetryableFetchException() => null,
    AuthException(:final message) => message,
    StorageException(:final message) => message,
    FunctionException(:final details, :final reasonPhrase) =>
      details is Map && details['error'] is String
          ? details['error'] as String
          : reasonPhrase ?? '서버 요청에 실패했습니다.',
    _ => '',
  };
  if (message == null) return const NetworkError.noConnection();
  if (message.isEmpty) return AppError.from(error);
  final upper = message.toUpperCase();
  for (final MapEntry(:key, :value) in _rpcErrors.entries) {
    if (upper.contains(key)) return BusinessError(value);
  }
  return UnexpectedError(message);
}

/// 저장소 메서드 본문을 감싸 모든 예외를 [AppError]로 통일한다.
Future<T> guarded<T>(Future<T> Function() body) async {
  try {
    return await body();
  } catch (error, stackTrace) {
    Error.throwWithStackTrace(mapSupabaseError(error), stackTrace);
  }
}
