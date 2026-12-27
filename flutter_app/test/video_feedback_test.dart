import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/app_constants.dart';
import 'package:flymate/core/app_error.dart';
import 'package:flymate/core/loading_state.dart';
import 'package:flymate/domain/entities/feedback.dart';
import 'package:flymate/domain/repositories/repositories.dart';
import 'package:flymate/presentation/common/mention_utils.dart';
import 'package:flymate/presentation/features/feedback/feedback_list_bloc.dart';
import 'package:flymate/presentation/features/notification/notification_bloc.dart';
import 'package:flymate/presentation/features/video/video_detail_bloc.dart';
import 'package:flymate/presentation/features/video/video_upload_bloc.dart';
import 'package:flymate/presentation/services/analytics.dart';
import 'package:flymate/presentation/services/video_processor.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';
import 'support/mocks.dart';

class MockProcessor extends Mock implements VideoProcessor {}

void main() {
  setUpAll(() {
    registerFallbacks();
    registerFallbackValue(Duration.zero);
    registerFallbackValue(VideoFile(file: File('x'), duration: Duration.zero));
  });

  group('영상 상세', () {
    late MockFeedbacks feedbacks;
    late MockComments comments;
    late MockStudies studies;
    late SpyAnalytics analytics;

    Future<VideoDetailBloc> open() async {
      feedbacks = MockFeedbacks();
      comments = MockComments();
      studies = MockStudies();
      analytics = SpyAnalytics();
      when(() => feedbacks.fetchFeedbacks(any()))
          .thenAnswer((_) async => [makeFeedback()]);
      when(() => feedbacks.observeFeedbacks(any()))
          .thenAnswer((_) => const Stream.empty());
      when(() => comments.fetchLatestComments(any()))
          .thenAnswer((_) async => {});
      when(() => studies.fetchStudy(any()))
          .thenAnswer((_) async => makeStudy());
      final bloc = VideoDetailBloc(
        video: makeVideo(uploaderId: meId),
        currentUserId: meId,
        feedbacks: feedbacks,
        comments: comments,
        studies: studies,
        videos: MockVideos(),
        blocks: MockBlocks(),
        analytics: analytics,
      )..add(const VideoDetailStarted());
      await pumpEventQueue();
      bloc.add(const FeedbackSheetOpened());
      await pumpEventQueue();
      return bloc;
    }

    test('피드백은 재생 시점과 멘션을 담아 등록하고 분석에 남긴다', () async {
      final bloc = await open();
      final created = makeFeedback(id: 'new', authorId: meId);
      when(
        () => feedbacks.createFeedback(
          videoId: any(named: 'videoId'),
          content: any(named: 'content'),
          timestamp: any(named: 'timestamp'),
          mentionedUserIds: any(named: 'mentionedUserIds'),
        ),
      ).thenAnswer((_) async => created);
      bloc.add(
        const ComposerSubmitted('@박서준 좋아요', timestamp: Duration(seconds: 7)),
      );
      await pumpEventQueue();
      verify(
        () => feedbacks.createFeedback(
          videoId: 'video-1',
          content: '@박서준 좋아요',
          timestamp: const Duration(seconds: 7),
          mentionedUserIds: [otherId],
        ),
      ).called(1);
      expect(bloc.state.submission, isA<Loaded<void>>());
      expect(bloc.state.lastCreated, created);
      expect(bloc.state.feedbacks.valueOrNull, contains(created));
      expect(analytics.names, contains(AnalyticsEvents.feedbackWritten));
    });

    test('답글 대상이 있으면 답글로 등록한다', () async {
      final bloc = await open();
      when(
        () => comments.createComment(
          feedbackId: any(named: 'feedbackId'),
          content: any(named: 'content'),
          mentionedUserIds: any(named: 'mentionedUserIds'),
        ),
      ).thenAnswer(
        (_) async => FeedbackComment(
          id: 'c',
          feedbackId: 'feedback-1',
          studyId: studyId,
          authorId: meId,
          authorName: '김지원',
          content: '고마워요',
          createdAt: now,
        ),
      );
      bloc
        ..add(ReplyTargetChanged(makeFeedback()))
        ..add(const ComposerSubmitted('고마워요', timestamp: Duration.zero));
      await pumpEventQueue();
      expect(bloc.state.replyTarget, null);
      expect(bloc.state.feedbacks.valueOrNull?.single.commentCount, 1);
    });
  });

  group('업로드', () {
    late MockProcessor processor;
    late MockVideos videos;
    late File file;

    setUp(() {
      processor = MockProcessor();
      videos = MockVideos();
      file = File('${Directory.systemTemp.createTempSync().path}/v.mp4')
        ..writeAsBytesSync([1, 2, 3]);
    });
    tearDown(() => file.parent.deleteSync(recursive: true));

    VideoUploadBloc make(UploadDestination destination, Duration duration) {
      when(
        () => processor.process(
          any(),
          start: any(named: 'start'),
          maximumDuration: any(named: 'maximumDuration'),
        ),
      ).thenAnswer((_) async => VideoFile(file: file, duration: duration));
      return VideoUploadBloc(
        destination: destination,
        videos: videos,
        quickFeedback: MockQuick(),
        processor: processor,
        analytics: SpyAnalytics(),
      );
    }

    test('빠른 피드백은 60초, 스터디는 3분까지만 허용한다', () async {
      expect(AppConstants.maxVideoDuration, const Duration(minutes: 3));
      const minute = Duration(seconds: 61);
      final quick = make(const QuickFeedbackUpload(), minute)
        ..add(const VideoPicked('a'));
      final study = make(const StudyUpload(studyId), minute)
        ..add(const VideoPicked('a'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(quick.state.video, null);
      expect(
        quick.state.error,
        const BusinessError(BusinessErrorType.quickFeedbackVideoTooLong),
      );
      expect(study.state.video, isNotNull);
    });

    test('업로드에 실패하면 입력을 유지하고 다시 시도할 수 있다', () async {
      final bloc = make(const StudyUpload(studyId), const Duration(seconds: 9))
        ..add(const VideoPicked('a'))
        ..add(const UploadFormChanged(title: '제목'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      when(
        () => videos.uploadVideo(
          studyId: any(named: 'studyId'),
          title: any(named: 'title'),
          video: any(named: 'video'),
          focusPoints: any(named: 'focusPoints'),
          feedbackRequest: any(named: 'feedbackRequest'),
          onProgress: any(named: 'onProgress'),
        ),
      ).thenThrow(const NetworkError.timeout());
      bloc.add(const UploadSubmitted());
      await pumpEventQueue();
      expect(bloc.state.status, UploadStatus.editing);
      expect(bloc.state.error, const NetworkError.timeout());
      expect(bloc.state.isValid, true);
    });
  });

  test('받은 피드백은 20개씩 이어서 받는다', () async {
    final feedbacks = MockFeedbacks();
    final page = [
      for (var i = 0; i < AppConstants.defaultPageSize; i++)
        makeFeedback(id: '$i'),
    ];
    when(() => feedbacks.fetchReceived(meId)).thenAnswer((_) async => page);
    when(() => feedbacks.fetchReceived(meId, cursor: page.last.createdAt))
        .thenAnswer((_) async => [makeFeedback(id: 'last')]);
    final bloc = FeedbackListBloc(
      direction: FeedbackDirection.received,
      userId: meId,
      feedbacks: feedbacks,
      blocks: MockBlocks(),
    )..add(const FeedbackListStarted());
    await pumpEventQueue();
    expect(bloc.state.hasMore, true);
    bloc.add(const FeedbackListNextPageRequested());
    await pumpEventQueue();
    expect(bloc.state.feedbacks.valueOrNull, hasLength(21));
    expect(bloc.state.hasMore, false);
  });

  test('알림 읽음 처리에 실패하면 되돌린다', () async {
    final app = AppHarness();
    when(() => app.notifications.markAsRead(any())).thenThrow(Exception());
    final bloc = NotificationBloc(repository: app.notifications, userId: meId)
      ..add(const NotificationsStarted());
    bloc.add(const NotificationsOpened());
    await pumpEventQueue();
    bloc.add(NotificationRead(bloc.state.page.items.first));
    await pumpEventQueue();
    expect(bloc.state.unreadCount, 3);
    expect(bloc.state.page.items.first.isRead, false);
    app.liveNotifications.add(makeNotification(id: 'live'));
    await pumpEventQueue();
    expect(bloc.state.unreadCount, 4);
    expect(bloc.state.latest?.id, 'live');
  });

  test('멘션을 찾고 완성한다', () {
    final members = makeStudy().members;
    expect(MentionUtils.activeQuery('안녕 @박'), '박');
    expect(MentionUtils.activeQuery('안녕 @박서준 님'), null);
    expect(MentionUtils.complete('안녕 @박', '박서준'), '안녕 @박서준 ');
    expect(MentionUtils.mentionedUserIds('@전체 확인', members), {meId, otherId});
    expect(MentionUtils.mentionedUserIds('@없는사람', members), isEmpty);
  });
}
