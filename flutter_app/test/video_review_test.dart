import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/video_cache.dart';
import 'package:flymate/domain/entities/feedback.dart';
import 'package:flymate/presentation/app/session_cubit.dart';
import 'package:flymate/presentation/design_system/design_system.dart';
import 'package:flymate/presentation/features/video/feedback_cues.dart';
import 'package:flymate/presentation/features/video/video_feed_bloc.dart';
import 'package:flymate/presentation/features/video/video_feed_view.dart';
import 'package:flymate/presentation/features/video/video_session.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:mocktail/mocktail.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/fake_video_platform.dart';
import 'support/fixtures.dart';
import 'support/mocks.dart';

/// 재생 위치만 바꿀 수 있는 세션
class _FakeSession extends ChangeNotifier implements VideoSession {
  @override
  Duration position = Duration.zero;
  @override
  bool isPlaying = false;

  void moveTo(double seconds) {
    position = Duration(milliseconds: (seconds * 1000).round());
    notifyListeners();
  }

  /// 실제 플레이어처럼 0.1초씩 흘려보낸다.
  void playTo(int seconds) {
    while (position < Duration(seconds: seconds)) {
      position += const Duration(milliseconds: 100);
      notifyListeners();
    }
  }

  @override
  void playFrom(Duration target) {
    isPlaying = true;
    position = target;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Feedback _at(int seconds, String id, {String authorId = otherId}) => Feedback(
  id: id,
  videoId: 'video-1',
  studyId: studyId,
  authorId: authorId,
  authorName: '박서준',
  content: '내용 $id',
  timestamp: Duration(seconds: seconds),
  createdAt: now,
);

void main() {
  group('재생 위치에 맞는 피드백', () {
    late _FakeSession session;
    late FeedbackCues cues;

    setUp(() {
      session = _FakeSession();
      cues = FeedbackCues(session)
        ..feedbacks = [_at(10, 'a'), _at(30, 'b'), _at(30, 'c'), _at(60, 'd')];
    });

    test('남긴 시점 2초 전에 나타나고 5초 뒤에 사라진다', () {
      session.playTo(7);
      expect(cues.active, null);
      session.playTo(8);
      expect(cues.active?.id, 'a');
      session.playTo(15);
      expect(cues.active, null);
      expect(cues.previous?.id, 'a');
      expect(cues.next?.id, 'b');
    });

    test('같은 시점의 피드백도 건너뛰지 않고 차례로 보여준다', () {
      session.playTo(28);
      expect(cues.active?.id, 'b');
      session.playTo(31);
      expect(cues.active?.id, 'c');
    });

    test('슬라이더로 옮기면 그 위치에 맞춘다', () {
      session.moveTo(59);
      expect(cues.active?.id, 'd');
      session.moveTo(45);
      expect(cues.active, null);
      expect(cues.next?.id, 'd');
      session.moveTo(0);
      expect(cues.next?.id, 'a');
    });

    test('고른 피드백의 장면 앞에서부터 재생한다', () {
      cues.jumpTo(cues.feedbacks[2]);
      expect(session.isPlaying, true);
      expect(session.position, const Duration(seconds: 28));
      expect(cues.active?.id, 'c');
      expect(cues.previous?.id, 'b');
    });

    test('보던 피드백이 삭제되면 남은 목록에 맞춘다', () {
      session.playTo(9);
      cues.feedbacks = [_at(30, 'b')];
      expect(cues.active, null);
      expect(cues.next?.id, 'b');
    });
  });

  group('플레이어', () {
    late AppHarness app;
    late FakeVideoPlatform player;

    Future<void> settle(WidgetTester tester, int milliseconds) async {
      for (var i = 0; i < milliseconds ~/ 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> open(
      WidgetTester tester, {
      String uploaderId = meId,
      String? focusedFeedbackId,
    }) async {
      registerFallbackValue(Uri());
      VideoPlayerPlatform.instance = player = FakeVideoPlatform();
      app = AppHarness(user: makeUser());
      final cache = MockVideoCache();
      when(() => cache.localUri(any()))
          .thenAnswer((_) async => Uri.parse('https://example.com/v.mp4'));
      when(
        () => app.videos.fetchFeedVideos(any(), cursor: any(named: 'cursor')),
      ).thenAnswer((_) async => [makeVideo(uploaderId: uploaderId)]);
      when(() => app.feedbacks.fetchFeedbacks(any())).thenAnswer(
        (_) async => [
          _at(3, 'mine', authorId: meId),
          _at(10, 'a'),
          _at(30, 'b'),
        ],
      );
      when(() => app.feedbacks.observeFeedbacks(any()))
          .thenAnswer((_) => const Stream.empty());
      when(
        () => app.feedbacks.acknowledgeFeedback(
          any(),
          acknowledged: any(named: 'acknowledged'),
        ),
      ).thenAnswer(
        (_) async => _at(10, 'a').copyWith(acknowledgedAt: () => now),
      );
      mockPlatformChannels(tester);
      tester.view
        ..physicalSize = const Size(1179, 2556)
        ..devicePixelRatio = 3
        ..padding = const FakeViewPadding(top: 177)
        ..viewPadding = const FakeViewPadding(top: 177);
      addTearDown(tester.view.reset);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        app.build(
          child: RepositoryProvider<VideoCache>.value(
            value: cache,
            child: BlocProvider(
              create: (_) => SessionCubit(makeUser()),
              child: MaterialApp(
                navigatorKey: navigator,
                theme: FMTheme.light,
                home: const SizedBox(),
              ),
            ),
          ),
        ),
      );
      navigator.currentState!.push(
        VideoFeedPage.route(
          scope: const StudyFeed(studyId),
          focusedFeedbackId: focusedFeedbackId,
        ),
      );
      await settle(tester, 500);
    }

    /// 재생 타이머가 테스트 뒤에 남지 않게 화면을 내린다.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 200);
    }

    testWidgets('내 영상은 재생하면서 받은 피드백을 보고 바로 확인 표시한다', (tester) async {
      await open(tester);
      // 내가 남긴 메모는 받은 피드백으로 세지 않는다
      expect(find.text('확인할 피드백 2개'), findsOneWidget);
      await tester.tap(find.byTooltip('다음 피드백'));
      await settle(tester, 500);
      expect(find.text('내용 a'), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(player.position, greaterThanOrEqualTo(const Duration(seconds: 8)));

      await tester.tap(find.text('확인'));
      await settle(tester, 300);
      verify(() => app.feedbacks.acknowledgeFeedback('a', acknowledged: true))
          .called(1);
      expect(find.text('확인함'), findsOneWidget);
      await settle(tester, 8000);
      expect(find.text('확인할 피드백 1개'), findsOneWidget);
      await close(tester);
    });

    testWidgets('시트에서 장면을 재생하고, 입력을 시작하면 멈춘다', (tester) async {
      await open(tester);
      await tester.tap(find.byIcon(Icons.chat_bubble));
      await settle(tester, 500);
      expect(player.isPlaying, false);
      await tester.tap(find.text('0:10'));
      await settle(tester, 500);
      expect(player.isPlaying, true);
      // 영상은 노치와 시트 사이에 놓인다
      expect(
        tester.getTopLeft(find.byType(AspectRatio)).dy,
        greaterThanOrEqualTo(59),
      );
      expect(
        tester.getBottomLeft(find.byType(AspectRatio)).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('피드백 3')).dy),
      );
      await tester.tap(find.byType(TextField));
      await settle(tester, 500);
      expect(player.isPlaying, false);
      await close(tester);
    });

    testWidgets('맨 위에서 당기면 새로 올라온 영상을 보여준다', (tester) async {
      await open(tester);
      when(
        () => app.videos.fetchFeedVideos(any(), cursor: any(named: 'cursor')),
      ).thenAnswer(
        (_) async => [
          makeVideo(id: 'video-2', uploaderId: meId, title: '새 영상'),
          makeVideo(uploaderId: meId),
        ],
      );
      await tester.drag(find.byType(PageView), const Offset(0, 500));
      await settle(tester, 1500);
      expect(find.text('새 영상'), findsOneWidget);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      await close(tester);
    });

    testWidgets('미확인만 모아 본다', (tester) async {
      await open(tester);
      await tester.tap(find.byIcon(Icons.chat_bubble));
      await settle(tester, 500);
      expect(find.text('내용 mine'), findsOneWidget);
      await tester.tap(find.text('미확인 2'));
      await settle(tester, 300);
      expect(find.text('내용 mine'), findsNothing);
      expect(find.text('내용 a'), findsOneWidget);
      await close(tester);
    });

    testWidgets('알림으로 들어오면 시트를 열고 그 장면을 재생한다', (tester) async {
      await open(tester, focusedFeedbackId: 'b');
      await settle(tester, 500);
      expect(find.byType(TextField), findsOneWidget);
      expect(player.isPlaying, true);
      expect(
        player.position,
        greaterThanOrEqualTo(const Duration(seconds: 28)),
      );
      // 강조를 지우는 타이머까지 흘린다
      await settle(tester, 2500);
      await close(tester);
    });

    testWidgets('남의 영상에는 피드백 넘겨 보기를 두지 않는다', (tester) async {
      await open(tester, uploaderId: otherId);
      expect(find.byTooltip('다음 피드백'), findsNothing);
      expect(find.text('시선 처리를 봐주세요'), findsOneWidget);
      await close(tester);
    });
  });
}
