import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/video_cache.dart';
import 'package:flymate/data/mappers.dart';
import 'package:flymate/data/services/storage_service.dart';
import 'package:flymate/domain/entities/notification.dart';
import 'package:flymate/domain/entities/recruit.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('저장 경로는 네이티브 iOS 앱과 같은 대소문자를 쓴다', () {
    expect(StoragePaths.video('ab', 'cd'), 'AB/CD.mp4');
    expect(StoragePaths.quickThumbnail('AB', 'cd'), 'quick/ab/CD.jpg');
  });

  test('모르는 서버 값은 안전한 기본값으로 읽는다', () {
    final notification = Mappers.notification({
      'id': 'n',
      'recipient_id': 'u',
      'type': 'something_new',
      'title': 't',
      'body': 'b',
      'is_read': false,
      'created_at': '2026-12-25T01:02:03.456789+00:00',
    });
    expect(notification.type, NotificationType.feedbackOnMyVideo);
    expect(
      notification.createdAt.toUtc(),
      DateTime.utc(2026, 12, 25, 1, 2, 3, 456, 789),
    );

    final post = Mappers.recruitPost({
      'id': 'p',
      'title': 't',
      'description': 'd',
      'field': 'pilot',
      'meeting_type': 'hybrid',
      'schedule': 's',
      'start_date': '2026-12-25T00:00:00Z',
      'max_members': 4,
      'deadline': '2026-12-25T00:00:00Z',
      'requirement': 'r',
      'contact_method': 'c',
      'author_id': 'u',
      'author_name': '이름',
      'status': 'recruiting',
      'comment_count': 0,
      'created_at': '2026-12-25T00:00:00Z',
    });
    expect(post.field, RecruitField.etc);
    expect(post.meetingType, RecruitMeetingType.hybrid);
  });

  group('영상 캐시', () {
    late Directory directory;
    late int requests;
    var status = 200;
    var clock = DateTime(2026);
    late VideoCache cache;

    setUp(() {
      directory = Directory.systemTemp.createTempSync();
      requests = 0;
      status = 200;
      clock = DateTime(2026);
      cache = VideoCache(
        client: MockClient((_) async {
          requests++;
          return http.Response('video', status);
        }),
        directory: () async => directory,
        now: () => clock,
      );
    });
    tearDown(() => directory.deleteSync(recursive: true));

    Uri url(String token, [String name = 'a']) =>
        Uri.parse('https://example.com/videos/$name.mp4?token=$token');

    test('서명 토큰이 달라도 한 번만 내려받는다', () async {
      final files = await Future.wait([
        cache.localUri(url('1')),
        cache.localUri(url('2')),
      ]);
      expect(await cache.localUri(url('3')), files.first);
      expect(files.first.isScheme('file'), true);
      expect(requests, 1);
    });

    test('실패하면 원본 주소로 재생하고 파일을 남기지 않는다', () async {
      status = 403;
      expect(await cache.localUri(url('1')), url('1'));
      expect(directory.listSync(), isEmpty);
    });

    test('오래 보지 않은 영상만 지운다', () async {
      await cache.localUri(url('1', 'old'));
      clock = DateTime(2026, 1, 9);
      await cache.localUri(url('1', 'new'));
      File('${directory.path}/videos_old.mp4')
          .setLastModifiedSync(DateTime(2026));
      File('${directory.path}/videos_new.mp4').setLastModifiedSync(clock);
      await cache.purgeStale();
      expect(directory.listSync().map((f) => f.uri.pathSegments.last), [
        'videos_new.mp4',
      ]);
    });
  });
}
