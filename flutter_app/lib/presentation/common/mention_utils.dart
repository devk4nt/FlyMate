import '../../domain/entities/study.dart';

/// @멘션 파싱 유틸리티
abstract final class MentionUtils {
  static const everyone = '전체';

  static final _mention = RegExp(r'@(\S+)');

  /// 본문의 @멘션과 이름이 일치하는 멤버 ID
  static Set<String> mentionedUserIds(
    String content,
    List<StudyMember> members,
  ) => {
    for (final match in _mention.allMatches(content))
      if (match[1] == everyone)
        ...members.map((m) => m.userId)
      else
        ...members
            .where((m) => m.userName == match[1])
            .take(1)
            .map((m) => m.userId),
  };

  /// 입력 중인 멘션 검색어. 마지막 '@' 뒤에 공백이 있으면 멘션 입력이 아니다.
  static String? activeQuery(String text) {
    final index = text.lastIndexOf('@');
    if (index < 0) return null;
    final query = text.substring(index + 1);
    return query.contains(' ') ? null : query;
  }

  static List<StudyMember> suggestions(
    String query,
    List<StudyMember> members,
  ) => members
      .where((m) => m.userName.toLowerCase().contains(query.toLowerCase()))
      .toList();

  /// 입력 중이던 '@검색어'를 선택한 이름으로 완성한다.
  static String complete(String text, String name) {
    final index = text.lastIndexOf('@');
    return index < 0 ? text : '${text.substring(0, index)}@$name ';
  }
}
