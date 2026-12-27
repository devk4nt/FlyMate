import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/presentation/app/deep_link.dart';

void main() {
  DeepLink? parse(String uri) => DeepLink.fromUri(Uri.parse(uri));
  const landing = 'https://devk4nt.github.io/flymate-site/invite.html';

  test('초대 코드를 커스텀 스킴과 랜딩 페이지에서 읽는다', () {
    expect(parse('flymate://invite?code=ABC123'), const InviteLink('ABC123'));
    expect(parse('$landing?utm=x&code=ABC123'), const InviteLink('ABC123'));
  });

  test('코드가 없거나 다른 주소면 무시한다', () {
    for (final uri in [
      'flymate://invite',
      'flymate://invite?code=',
      'flymate://other?code=ABC123',
      'kakao123://oauth?code=ABC123',
      'https://devk4nt.github.io/flymate-site/terms.html?code=ABC123',
      'https://example.com/flymate-site/invite.html?code=ABC123',
      'http://devk4nt.github.io/flymate-site/invite.html?code=ABC123',
    ]) {
      expect(parse(uri), null, reason: uri);
    }
  });

  test('푸시 페이로드의 목적지를 고른다', () {
    expect(DeepLink.fromPush({'recruitPostId': 'A'}), const RecruitLink());
    expect(
      DeepLink.fromPush({'quickFeedbackRequestId': 'A'}),
      const QuickFeedbackLink(),
    );
    expect(
      DeepLink.fromPush({'type': 'join_request', 'studyId': 'ABC'}),
      const JoinRequestsLink('abc'),
    );
    expect(
      DeepLink.fromPush({'type': 'join_request_approved', 'studyId': 'ABC'}),
      const StudyLink('abc'),
    );
    expect(
      DeepLink.fromPush({'videoId': 'V', 'feedbackId': 'F'}),
      const VideoLink('v', feedbackId: 'f'),
    );
    expect(DeepLink.fromPush({'videoId': ''}), null);
    expect(DeepLink.fromPush({}), null);
  });
}
