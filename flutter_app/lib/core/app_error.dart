import 'dart:async';
import 'dart:io';

import 'package:equatable/equatable.dart';

import 'app_constants.dart';

/// 앱 전역 에러 계층 — Network / Business / Unexpected.
sealed class AppError extends Equatable implements Exception {
  const AppError();

  /// 사용자에게 보여줄 한국어 메시지
  String get message;

  /// 임의의 예외를 [AppError]로 변환한다. 이미 [AppError]면 그대로 돌려준다.
  factory AppError.from(Object error) => switch (error) {
    final AppError e => e,
    SocketException() => const NetworkError.noConnection(),
    TimeoutException() => const NetworkError.timeout(),
    _
        when '$error'.contains('SocketException') ||
            '$error'.contains('Failed host lookup') =>
      const NetworkError.noConnection(),
    _ => UnexpectedError('$error'),
  };

  @override
  String toString() => message;
}

final class NetworkError extends AppError {
  const NetworkError.noConnection() : message = '네트워크 연결을 확인해주세요.';
  const NetworkError.timeout() : message = '요청 시간이 초과되었습니다. 다시 시도해주세요.';
  const NetworkError.invalidResponse() : message = '잘못된 응답을 받았습니다.';

  @override
  final String message;

  @override
  List<Object?> get props => [message];
}

final class UnexpectedError extends AppError {
  const UnexpectedError(this.message);

  @override
  final String message;

  @override
  List<Object?> get props => [message];
}

enum BusinessErrorType {
  videoTooLong,
  quickFeedbackVideoTooLong,
  videoTooLarge,
  invalidVideoFormat,
  studyFull,
  unauthorized,
  invalidInviteCode,
  alreadyJoined,
  alreadyRequested,
  requestAlreadyHandled,
  requestNotFound,
  notFound,
  maxOwnedStudiesReached,
  maxJoinedStudiesReached,
  ownerMustTransferBeforeLeave,
  nameAlreadyTaken,
  activeQuickFeedbackExists,
  quickFeedbackUnavailable,
  quickFeedbackExpired,
  studyNotLinked,
  recruitClosed,
}

final class BusinessError extends AppError {
  const BusinessError(this.type);

  final BusinessErrorType type;

  @override
  String get message => switch (type) {
    .videoTooLong =>
      '영상은 최대 ${AppConstants.maxVideoDuration.inMinutes}분까지 업로드할 수 있습니다.',
    .quickFeedbackVideoTooLong =>
      '빠른 피드백 영상은 최대 ${AppConstants.maxQuickFeedbackVideoDuration.inSeconds}초까지 업로드할 수 있습니다.',
    .videoTooLarge => '영상 파일 크기가 너무 큽니다. 더 짧은 영상을 선택해주세요.',
    .invalidVideoFormat => '지원하지 않는 영상 형식입니다.',
    .studyFull => '스터디 인원이 가득 찼습니다.',
    .unauthorized => '권한이 없습니다. 다시 로그인해주세요.',
    .invalidInviteCode => '유효하지 않은 초대 코드입니다.',
    .alreadyJoined => '이미 참여 중인 스터디입니다.',
    .alreadyRequested => '이미 참여 요청을 보낸 스터디입니다.',
    .studyNotLinked => '아직 스터디방이 열리지 않은 모집 글입니다.',
    .recruitClosed => '모집이 마감된 글입니다.',
    .requestAlreadyHandled => '이미 처리된 요청입니다.',
    .requestNotFound => '참여 요청을 찾을 수 없습니다.',
    .notFound => '요청한 항목을 찾을 수 없습니다.',
    .maxOwnedStudiesReached =>
      '스터디는 최대 ${AppConstants.maxOwnedStudies}개까지 만들 수 있습니다.',
    .maxJoinedStudiesReached =>
      '참여할 수 있는 스터디는 최대 ${AppConstants.maxJoinedStudies}개입니다.',
    .ownerMustTransferBeforeLeave => '팀장은 다른 멤버에게 팀장을 위임한 후 탈퇴할 수 있습니다.',
    .nameAlreadyTaken => '이미 사용 중인 이름입니다. 다른 이름을 입력해주세요.',
    .activeQuickFeedbackExists => '진행 중인 빠른 피드백 요청을 먼저 완료해주세요.',
    .quickFeedbackUnavailable => '이미 배정되었거나 참여할 수 없는 요청입니다. 다른 영상을 선택해주세요.',
    .quickFeedbackExpired => '피드백 작성 시간이 만료되었습니다.',
  };

  @override
  List<Object?> get props => [type];
}
