import 'package:equatable/equatable.dart';

enum AuthProvider { apple, kakao }

class User extends Equatable {
  const User({
    required this.id,
    required this.email,
    required this.name,
    this.profileImageUrl,
    required this.provider,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String name;
  final String? profileImageUrl;
  final AuthProvider provider;
  final DateTime createdAt;

  /// 카카오 이메일 미동의 시 서버가 발급하는 내부용 이메일은 노출하지 않는다.
  String get displayEmail =>
      email.endsWith('@kakao.flymate.app') ? '카카오 계정' : email;

  /// 서버 기본 이름(`User`, `User28` 등) 여부 — `handle_new_user()` 트리거가 넣는 값
  bool get hasPlaceholderName => RegExp(r'^User\d*$').hasMatch(name);

  @override
  List<Object?> get props => [
    id,
    email,
    name,
    profileImageUrl,
    provider,
    createdAt,
  ];
}

/// 참여 중인 모든 스터디를 합산한 활동 통계
class ActivityStats extends Equatable {
  const ActivityStats({
    required this.studiesCount,
    required this.videosUploadedCount,
    required this.feedbackReceivedCount,
    required this.feedbackGivenCount,
  });

  final int studiesCount;
  final int videosUploadedCount;
  final int feedbackReceivedCount;
  final int feedbackGivenCount;

  @override
  List<Object?> get props => [
    studiesCount,
    videosUploadedCount,
    feedbackReceivedCount,
    feedbackGivenCount,
  ];
}

/// 내가 차단한 사용자
class BlockedUser extends Equatable {
  const BlockedUser({
    required this.id,
    required this.name,
    required this.blockedAt,
  });

  final String id;
  final String name;
  final DateTime blockedAt;

  @override
  List<Object?> get props => [id, name, blockedAt];
}
