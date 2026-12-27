import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/core/app_error.dart';
import 'package:flymate/core/loading_state.dart';
import 'package:flymate/domain/entities/recruit.dart';
import 'package:flymate/domain/repositories/repositories.dart';
import 'package:flymate/presentation/features/recruit/recruit_detail_bloc.dart';
import 'package:flymate/presentation/features/recruit/recruit_form_bloc.dart';
import 'package:flymate/presentation/features/recruit/recruit_list_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';
import 'support/mocks.dart';

void main() {
  late MockRecruit recruit;
  late MockStudies studies;
  late MockBlocks blocks;

  setUp(() {
    registerFallbacks();
    recruit = MockRecruit();
    studies = MockStudies();
    blocks = MockBlocks();
  });

  group('작성', () {
    RecruitFormState filled() =>
        RecruitFormState.initial(now: DateTime(2026, 12)).copyWith(
          title: '제목',
          description: '소개',
          field: RecruitField.announcer,
          schedule: '매주 월',
          requirement: '없음',
          contactMethod: '댓글',
        );

    test('필수값, 지역, 날짜 순서, 링크를 검증한다', () {
      final form = filled();
      expect(form.isValid, true);
      expect(form.copyWith(title: '  ').isValid, false);
      final offline = form.copyWith(meetingType: RecruitMeetingType.offline);
      expect(offline.isValid, false);
      expect(offline.copyWith(region: '서울').isValid, true);
      expect(form.copyWith(startDate: DateTime(2026, 12, 2)).isValid, false);
      expect(
        form.copyWith(endDate: () => DateTime(2026, 12, 1)).isValid,
        false,
      );
      expect(form.copyWith(link: 'javascript:alert(1)').isValid, false);
      expect(form.copyWith(link: 'https://open.kakao.com/o/a').isValid, true);
    });

    test('온라인으로 바꾸면 고른 지역을 보내지 않고, 실패하면 입력을 유지한다', () async {
      when(() => recruit.createPost(any()))
          .thenThrow(const BusinessError(BusinessErrorType.unauthorized));
      final bloc = RecruitFormBloc(recruit: recruit)
        ..add(RecruitFormChanged((_) => filled().copyWith(region: '서울')))
        ..add(const RecruitFormSubmitted());
      await pumpEventQueue();
      final draft =
          verify(() => recruit.createPost(captureAny())).captured.single
              as RecruitPostDraft;
      expect(draft.region, null);
      expect(bloc.state.error, isNotNull);
      expect(bloc.state.title, '제목');
      expect(bloc.state.saved, null);
    });

    test('스터디에서 시작하면 정보를 채우고, 수정하면 글을 갱신한다', () async {
      final study = makeStudy();
      final prefilled = RecruitFormBloc(study: study, recruit: recruit).state;
      expect(prefilled.title, study.name);
      expect(prefilled.hasChanges, false);

      final post = makePost();
      when(() => recruit.updatePost(post.id, any()))
          .thenAnswer((_) async => post);
      final editing = RecruitFormBloc(post: post, recruit: recruit)
        ..add(const RecruitFormSubmitted());
      await pumpEventQueue();
      expect(editing.state.saved, post);
    });
  });

  group('목록', () {
    test('필터를 바꾼 뒤 늦게 온 이전 결과는 버린다', () async {
      when(() => recruit.fetchPosts(const RecruitPostFilter())).thenAnswer(
        (_) => Future.delayed(
          const Duration(milliseconds: 50),
          () => [makePost(id: 'old')],
        ),
      );
      const filter = RecruitPostFilter(recruitingOnly: true);
      when(() => recruit.fetchPosts(filter))
          .thenAnswer((_) async => [makePost(id: 'new')]);
      final bloc = RecruitListBloc(recruit)
        ..add(const RecruitListStarted())
        ..add(const RecruitFilterChanged(filter));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(bloc.state.posts.valueOrNull?.single.id, 'new');
    });

    test('차단한 작성자의 글을 숨긴다', () async {
      when(() => recruit.fetchPosts(any())).thenAnswer(
        (_) async => [makePost(), makePost(id: 'mine', authorId: meId)],
      );
      final bloc = RecruitListBloc(recruit)..add(const RecruitListStarted());
      await pumpEventQueue();
      bloc.add(const RecruitAuthorBlocked(otherId));
      await pumpEventQueue();
      expect(bloc.state.posts.valueOrNull?.map((p) => p.id), ['mine']);
    });
  });

  group('상세', () {
    Future<RecruitDetailBloc> open({String currentUserId = meId}) async {
      final post = makePost(studyId: studyId);
      when(() => recruit.fetchPost(any())).thenAnswer((_) async => post);
      when(() => recruit.fetchComments(any())).thenAnswer(
        (_) async => [
          makeRecruitComment(),
          makeRecruitComment(id: 'reply', parentId: 'comment-1'),
        ],
      );
      final bloc = RecruitDetailBloc(
        post: post.copyWith(commentCount: 2),
        currentUserId: currentUserId,
        recruit: recruit,
        studies: studies,
        blocks: blocks,
        analytics: SpyAnalytics(),
      )..add(const RecruitDetailStarted());
      await pumpEventQueue();
      return bloc;
    }

    test('작성자에게는 가입 신청을 보여주지 않는다', () async {
      expect((await open()).state.canRequestJoin, true);
      expect((await open(currentUserId: otherId)).state.canRequestJoin, false);
    });

    test('이미 신청한 글은 다시 시도하지 않지만, 연결 오류는 다시 시도할 수 있다', () async {
      when(() => studies.requestJoinByPost(any()))
          .thenThrow(const NetworkError.noConnection());
      final bloc = await open()
        ..add(const RecruitJoinRequested());
      await pumpEventQueue();
      expect(bloc.state.joinRequest, isA<Idle<Object?>>());

      when(() => studies.requestJoinByPost(any()))
          .thenThrow(const BusinessError(BusinessErrorType.alreadyRequested));
      bloc.add(const RecruitJoinRequested());
      await pumpEventQueue();
      expect(bloc.state.joinRequest, isA<Failed<Object?>>());
    });

    test('댓글을 지우면 답글도 함께 사라진다', () async {
      when(() => recruit.deleteComment(any())).thenAnswer((_) async {});
      final bloc = await open();
      bloc.add(const RecruitCommentDeleted('comment-1'));
      await pumpEventQueue();
      expect(bloc.state.comments.valueOrNull, isEmpty);
      expect(bloc.state.post.commentCount, 0);
    });

    test('작성자를 차단하면 화면을 닫을 수 있게 알린다', () async {
      when(() => blocks.blockUser(any(), name: any(named: 'name')))
          .thenAnswer((_) async {});
      final bloc = await open();
      bloc.add(const RecruitUserBlocked(userId: otherId, name: '이하늘'));
      await pumpEventQueue();
      expect(bloc.state.blockedUserId, otherId);
      expect(bloc.state.message, null);
    });
  });
}
