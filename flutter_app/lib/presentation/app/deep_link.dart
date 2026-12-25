import 'package:equatable/equatable.dart';

import '../../core/app_constants.dart';

/// 푸시·초대 링크·알림이 여는 앱 내 목적지
sealed class DeepLink extends Equatable {
  const DeepLink();

  /// 커스텀 스킴(`flymate://invite?code=…`)과 초대 랜딩 페이지(https)를 해석한다.
  static DeepLink? fromUri(Uri uri) {
    final landing = Uri.parse(ServiceUrls.inviteLanding);
    final isInvite = switch (uri.scheme) {
      'flymate' => uri.host == 'invite',
      'https' => uri.host == landing.host && uri.path == landing.path,
      _ => false,
    };
    if (!isInvite) return null;
    final code = uri.queryParameters['code'] ?? '';
    return code.isEmpty ? null : InviteLink(code);
  }

  /// 푸시 data 페이로드를 해석한다.
  static DeepLink? fromPush(Map<String, dynamic> data) {
    String? value(String key) => switch (data[key]) {
      final String text when text.isNotEmpty => text.toLowerCase(),
      _ => null,
    };

    final type = value('type');
    if (value('recruitPostId') != null || type == 'recruit_post') {
      return const RecruitLink();
    }
    if (value('quickFeedbackRequestId') != null) {
      return const QuickFeedbackLink();
    }
    if (value('studyId') case final studyId?) {
      return type == 'join_request'
          ? JoinRequestsLink(studyId)
          : StudyLink(studyId);
    }
    if (value('videoId') case final videoId?) {
      return VideoLink(videoId, feedbackId: value('feedbackId'));
    }
    return null;
  }

  @override
  List<Object?> get props => const [];
}

final class InviteLink extends DeepLink {
  const InviteLink(this.code);
  final String code;

  @override
  List<Object?> get props => [code];
}

final class RecruitLink extends DeepLink {
  const RecruitLink();
}

final class QuickFeedbackLink extends DeepLink {
  const QuickFeedbackLink();
}

final class StudyLink extends DeepLink {
  const StudyLink(this.studyId);
  final String studyId;

  @override
  List<Object?> get props => [studyId];
}

final class JoinRequestsLink extends DeepLink {
  const JoinRequestsLink(this.studyId);
  final String studyId;

  @override
  List<Object?> get props => [studyId];
}

final class VideoLink extends DeepLink {
  const VideoLink(this.videoId, {this.feedbackId});
  final String videoId;
  final String? feedbackId;

  @override
  List<Object?> get props => [videoId, feedbackId];
}
