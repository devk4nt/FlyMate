import 'package:intl/intl.dart';

import 'app_constants.dart';

extension DateTimeFormatting on DateTime {
  /// 상대 시간 (예: "방금 전", "3분 전", "2시간 전", "3일 전")
  String get relativeString {
    final diff = DateTime.now().difference(this);
    if (diff.inSeconds < 60) return '방금 전';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    if (diff.inDays < 7) return '${diff.inDays}일 전';
    return koreanAbbreviated;
  }

  /// "2026년 8월 12일"
  String get koreanAbbreviated {
    final d = toLocal();
    return '${d.year}년 ${d.month}월 ${d.day}일';
  }

  /// "2026.08.12"
  String get dotFormatted => DateFormat('yyyy.MM.dd').format(toLocal());

  /// "8월 12일 (수)"
  String get koreanFormatted {
    final d = toLocal();
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    return '${d.month}월 ${d.day}일 (${weekdays[d.weekday - 1]})';
  }
}

extension DurationFormatting on Duration {
  /// 83초 → "1:23"
  String get minuteSecond =>
      '$inMinutes:${(inSeconds % 60).toString().padLeft(2, '0')}';

  /// 83초 → "01:23"
  String get paddedMinuteSecond =>
      '${inMinutes.toString().padLeft(2, '0')}:${(inSeconds % 60).toString().padLeft(2, '0')}';

  /// DB의 double 초 컬럼과 호환되는 값
  double get seconds => inMicroseconds / Duration.microsecondsPerSecond;
}

/// DB의 double 초를 [Duration]으로 변환한다.
Duration durationFromSeconds(num seconds) => Duration(
  microseconds: (seconds * Duration.microsecondsPerSecond).round(),
);

extension StringValidation on String {
  bool get isBlank => trim().isEmpty;

  /// 공백만 있으면 null, 아니면 trim한 문자열
  String? get nonBlankOrNull => isBlank ? null : trim();

  bool get isValidInviteCode =>
      RegExp('^[A-Z0-9]{${AppConstants.inviteCodeLength}}\$').hasMatch(this);
}
