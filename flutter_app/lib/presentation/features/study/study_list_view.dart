import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_constants.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/entities/study.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../notification/notification_bloc.dart';
import '../practice_mirror/practice_mirror_view.dart';
import '../quick_feedback/quick_feedback_view.dart';
import '../recruit/recruit_create_view.dart';
import '../video/video_upload_bloc.dart';
import '../video/video_upload_view.dart';
import 'study_detail_view.dart';
import 'study_form_views.dart';
import 'study_list_bloc.dart';

/// 홈 — 연습 시작, 빠른 피드백 현황, 내 스터디 목록
class StudyListView extends StatelessWidget {
  const StudyListView({super.key, required this.onNotificationTapped});

  final VoidCallback onNotificationTapped;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<StudyListBloc>();
    return TrackedScreen(
      name: Screens.studyList,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('FlyMate'),
          actions: [
            BlocSelector<NotificationBloc, NotificationState, int>(
              selector: (state) => state.unreadCount,
              builder: (context, count) => IconButton(
                tooltip: count > 0 ? '알림, 읽지 않은 알림 $count개' : '알림',
                onPressed: onNotificationTapped,
                icon: FMCountBadge(
                  count: count,
                  child: const Icon(Icons.notifications),
                ),
              ),
            ),
          ],
        ),
        floatingActionButton: Semantics(
          button: true,
          label: '미소 연습 거울',
          hint: '전면 카메라로 미소를 실시간 측정하는 연습 거울을 엽니다',
          excludeSemantics: true,
          child: FloatingActionButton(
            heroTag: 'practice_mirror',
            shape: const CircleBorder(),
            backgroundColor: FMColors.coral,
            onPressed: () {
              context.read<Analytics>().track(
                AnalyticsEvents.smileMirrorOpened,
              );
              Navigator.push(context, PracticeMirrorPage.route());
            },
            child: const Text('😊', style: TextStyle(fontSize: 28)),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: () => bloc.refresh(StudyListRefreshed.new),
          child: BlocBuilder<StudyListBloc, StudyListState>(
            builder: (context, state) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                FMSpacing.md,
                FMSpacing.xs,
                FMSpacing.md,
                88,
              ),
              children: [
                _PracticeHero(state),
                const SizedBox(height: FMSpacing.lg),
                _QuickFeedbackOverview(state.quickFeedback),
                if (state.myJoinRequests.isNotEmpty) ...[
                  const SizedBox(height: FMSpacing.md),
                  const FMSectionHeader('승인 대기 중'),
                  for (final request in state.myJoinRequests)
                    _PendingRequestCard(request),
                ],
                const SizedBox(height: FMSpacing.md),
                ..._studySection(context, state.studies),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _studySection(
    BuildContext context,
    LoadingState<List<Study>> state,
  ) => switch (state) {
    Idle() || Loading() => const [
      FMSectionHeader('내 스터디'),
      FMSkeleton(height: 148, radius: FMRadius.lg),
      SizedBox(height: FMSpacing.md),
      FMSkeleton(height: 148, radius: FMRadius.lg),
    ],
    Loaded(value: final studies) => [
      FMSectionHeader(
        '내 스터디',
        trailing: Text(
          '${studies.length}개',
          style: FMTypography.authorName.copyWith(color: context.colors.accent),
        ),
      ),
      if (studies.isEmpty)
        const FMCard(
          child: FMEmptyState(
            icon: Icons.groups,
            title: '함께 연습할 스터디를 찾아보세요',
            description: '직접 만들거나 초대 코드로 참여할 수 있어요.',
          ),
        ),
      for (final study in studies)
        Padding(
          padding: const EdgeInsets.only(bottom: FMSpacing.md),
          child: _StudyCard(study),
        ),
    ],
    Failed(:final error) => [
      FMErrorView(
        error: error,
        onRetry: () =>
            context.read<StudyListBloc>().add(const StudyListRefreshed()),
      ),
    ],
  };
}

/// 하위 화면을 열고, 돌아오면 피드백할 영상 개수를 갱신한다.
Future<void> _pushAndRefresh(BuildContext context, Route<Object?> route) async {
  final bloc = context.read<StudyListBloc>();
  await Navigator.push(context, route);
  if (!bloc.isClosed) bloc.add(const QuickFeedbackRefreshed());
}

/// 스터디 상세에서는 탈퇴·인원 변경이 일어날 수 있어 목록 전체를 갱신한다.
Future<void> openStudy(BuildContext context, Study study) async {
  final bloc = context.read<StudyListBloc>();
  await Navigator.push(context, StudyDetailPage.route(study));
  if (!bloc.isClosed) bloc.add(const StudyListRefreshed());
}

/// 초대 코드 입력 화면을 연다. 신청을 보냈으면 '승인 대기 중'에 바로 보이도록 갱신한다.
Future<void> openJoinStudy(
  BuildContext context, {
  String inviteCode = '',
}) async {
  final bloc = context.read<StudyListBloc>();
  final didRequest = await Navigator.push(
    context,
    JoinStudyPage.route(inviteCode: inviteCode),
  );
  if (didRequest ?? false) bloc.add(const StudyListRefreshed());
}

Future<void> _createStudy(BuildContext context) async {
  final bloc = context.read<StudyListBloc>();
  final study = await Navigator.push(context, StudyCreatePage.route());
  if (study == null) return;
  bloc.add(const StudyListRefreshed());
  if (!context.mounted) return;
  // 모집 글은 전 사용자에게 푸시가 나가는 경로라, 스터디를 만든 직후가 가장 좋은 유도 시점이다
  final wantsRecruit = await showConfirmDialog(
    context,
    title: '모집 글도 올릴까요?',
    message: "'${study.name}' 모집 글을 올리면 다른 사용자에게 알림이 가서 스터디원을 더 빨리 만날 수 있어요.",
    confirmTitle: '올리기',
    cancelTitle: '나중에',
  );
  if (!wantsRecruit || !context.mounted) return;
  final RecruitPost? post = await Navigator.push(
    context,
    RecruitCreatePage.route(study: study),
  );
  if (post != null) {
    bloc.add(RecruitPostLinked(postId: post.id, studyId: study.id));
  }
}

class _PracticeHero extends StatefulWidget {
  const _PracticeHero(this.state);

  final StudyListState state;

  static const _phrases = [
    '오늘도 한 번, 더 자신 있게',
    '카메라 앞에서도 나답게',
    '연습한 만큼 자연스러워져요',
    '오늘의 연습이 내일의 합격',
    '떨림도 준비의 일부예요',
    '시선은 정면, 마음은 편안하게',
    '미소가 가장 좋은 첫인상',
    '한 번 더, 어제보다 나아지게',
    '목소리에 자신감을 담아서',
    '준비된 만큼 흔들리지 않아요',
    '실전처럼, 매일 꾸준히',
    '나의 속도로, 멈추지 않고',
    '좋은 피드백이 성장의 지름길',
    '반복이 실력을 만들어요',
    '긴장은 잘하고 싶다는 증거',
    '오늘도 밝게, 또렷하게',
    '함께 연습하면 더 멀리 가요',
    '어제의 나와 비교하면 충분해요',
    '첫 문장부터 당당하게',
    '합격의 순간을 그리며 한 번 더',
  ];

  @override
  State<_PracticeHero> createState() => _PracticeHeroState();
}

class _PracticeHeroState extends State<_PracticeHero> {
  final _phrase =
      _PracticeHero._phrases[Random().nextInt(_PracticeHero._phrases.length)];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isFirst = widget.state.awaitingFirstUpload;
    final studies = widget.state.studies.valueOrNull;
    final subtitle = isFirst
        ? '${AppConstants.maxQuickFeedbackVideoDuration.inSeconds}초 영상이면 충분해요'
        : studies == null
        ? null
        : '스터디 ${studies.length}개 · 함께하는 멤버 ${studies.fold(0, (sum, s) => sum + s.memberCount)}명';
    final actions = [
      (
        isFirst ? '첫 영상 올리기' : '연습 시작',
        Icons.video_call,
        true,
        () => _startPractice(context),
      ),
      ('만들기', Icons.add, false, () => _createStudy(context)),
      ('코드 참여', Icons.confirmation_number, false, () => openJoinStudy(context)),
    ];
    return FMCard(
      color: c.supportSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: 24,
                  backgroundColor: c.background,
                  child: Icon(Icons.videocam, color: c.supportAccent),
                ),
              ),
              const SizedBox(width: FMSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isFirst ? '첫 영상을 올려 피드백을 받아보세요' : _phrase,
                      style: FMTypography.headline.copyWith(
                        color: c.brandTitle,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: FMTypography.caption.copyWith(
                          color: c.secondaryLabel,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: FMSpacing.sm),
          Wrap(
            spacing: FMSpacing.xs,
            runSpacing: FMSpacing.xs,
            children: [
              for (final (title, icon, isPrimary, onTap) in actions)
                TextButton.icon(
                  onPressed: onTap,
                  icon: Icon(icon, size: FMSizing.iconSm),
                  label: Text(title),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: FMSpacing.sm,
                    ),
                    textStyle: FMTypography.captionStrong,
                    backgroundColor: isPrimary ? c.primaryAction : c.background,
                    foregroundColor: isPrimary
                        ? c.onPrimaryAction
                        : c.brandTitle,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(FMRadius.sm),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 진행 중인 요청이 있으면 현황을, 없으면 바로 업로드 화면을 연다.
  void _startPractice(BuildContext context) {
    final dashboard = widget.state.quickFeedback.valueOrNull;
    final hasOpenRequest =
        dashboard?.latestRequest?.status == QuickFeedbackRequestStatus.open;
    _pushAndRefresh(
      context,
      dashboard != null && !hasOpenRequest
          ? VideoUploadPage.route(const QuickFeedbackUpload())
          : QuickFeedbackHubPage.route(),
    );
  }
}

class _QuickFeedbackOverview extends StatelessWidget {
  const _QuickFeedbackOverview(this.state);

  final LoadingState<QuickFeedbackDashboard> state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void open() => _pushAndRefresh(context, QuickFeedbackHubPage.route());
    switch (state) {
      case Idle() || Loading():
        return const FMSkeleton(height: 132, radius: FMRadius.lg);
      case Failed():
        return FMCard(
          onTap: open,
          child: Row(
            children: [
              Icon(Icons.refresh, color: c.supportAccent),
              const SizedBox(width: FMSpacing.xs),
              Expanded(
                child: Text('빠른 피드백 상태를 확인해보세요', style: FMTypography.headline),
              ),
            ],
          ),
        );
      case Loaded(value: final dashboard):
        final request = dashboard.latestRequest;
        final secondary = FMTypography.captionStrong.copyWith(
          color: c.secondaryLabel,
        );
        return Semantics(
          hint: '빠른 피드백 요청과 피드백할 영상을 확인합니다',
          child: FMCard(
            onTap: open,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.favorite, color: c.supportAccent),
                    const SizedBox(width: FMSpacing.sm),
                    Expanded(
                      child: Text(
                        '빠른 피드백',
                        style: FMTypography.headline.copyWith(
                          color: c.brandTitle,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right, color: c.secondaryLabel),
                  ],
                ),
                const SizedBox(height: FMSpacing.sm),
                if (request != null &&
                    request.status == QuickFeedbackRequestStatus.open) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '내 요청 진행 중',
                          style: FMTypography.authorName,
                        ),
                      ),
                      Text(
                        '${request.feedbackCount}/${request.targetFeedbackCount}',
                        style: secondary,
                      ),
                    ],
                  ),
                  const SizedBox(height: FMSpacing.xs),
                  LinearProgressIndicator(
                    value: request.feedbackCount / request.targetFeedbackCount,
                    borderRadius: BorderRadius.circular(FMRadius.sm),
                  ),
                ] else
                  Text(
                    '다른 사람의 영상에 피드백을 남기고, 내 영상도 피드백 받아보세요.',
                    style: FMTypography.callout.copyWith(
                      color: c.secondaryLabel,
                    ),
                  ),
                const SizedBox(height: FMSpacing.sm),
                Text(
                  '피드백할 영상 ${dashboard.availableRequests.length}개',
                  style: FMTypography.captionStrong.copyWith(
                    color: c.supportAccent,
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }
}

class _PendingRequestCard extends StatelessWidget {
  const _PendingRequestCard(this.request);

  final JoinRequest request;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: FMSpacing.xs),
      child: FMCard(
        child: Row(
          children: [
            Icon(Icons.hourglass_top, color: c.attention),
            const SizedBox(width: FMSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.studyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FMTypography.headline.copyWith(color: c.brandTitle),
                  ),
                  Text(
                    '방장 승인을 기다리고 있어요',
                    style: FMTypography.caption.copyWith(
                      color: c.secondaryLabel,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () async {
                final bloc = context.read<StudyListBloc>();
                if (await showConfirmDialog(
                  context,
                  title: '가입 신청을 철회할까요?',
                  message:
                      "'${request.studyName}' 가입 신청이 취소됩니다. 다시 신청하려면 초대 코드가 필요해요.",
                  confirmTitle: '철회',
                  isDestructive: true,
                )) {
                  bloc.add(JoinRequestCanceled(request));
                }
              },
              child: Text(
                '철회',
                semanticsLabel: '${request.studyName} 가입 신청 철회',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudyCard extends StatelessWidget {
  const _StudyCard(this.study);

  final Study study;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final members = study.members.take(3).toList();
    void open() => openStudy(context, study);
    return Semantics(
      button: true,
      label: '${study.name}, 멤버 ${study.memberCount}명, 최대 ${study.maxMembers}명',
      hint: '스터디의 영상과 피드백을 보려면 이중 탭하세요',
      excludeSemantics: true,
      onTap: open,
      child: FMCard(
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: members.isEmpty ? 0 : 24.0 * members.length + 12,
                  height: 36,
                  child: Stack(
                    children: [
                      for (final (index, member) in members.indexed)
                        Positioned(
                          left: 24.0 * index,
                          child: CircleAvatar(
                            radius: 18,
                            backgroundColor: c.elevatedBackground,
                            child: FMProfileImage(
                              url: member.profileImageUrl,
                              name: member.userName,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: FMSpacing.sm),
                Expanded(
                  child: Text(
                    '멤버 ${study.memberCount}명',
                    style: FMTypography.captionStrong.copyWith(
                      color: c.secondaryLabel,
                    ),
                  ),
                ),
                Icon(Icons.arrow_outward, size: 18, color: c.supportAccent),
              ],
            ),
            const SizedBox(height: FMSpacing.sm),
            Text(
              study.name,
              style: FMTypography.headline.copyWith(color: c.brandTitle),
            ),
            const SizedBox(height: FMSpacing.xs),
            Text(
              study.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: FMTypography.feedBody.copyWith(color: c.secondaryLabel),
            ),
            if (study.notice case final notice? when notice.isNotEmpty) ...[
              const SizedBox(height: FMSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: FMSpacing.sm,
                  vertical: FMSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: c.supportAccent.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(FMRadius.sm),
                ),
                child: Row(
                  children: [
                    Icon(Icons.campaign, size: 16, color: c.supportAccent),
                    const SizedBox(width: FMSpacing.xs),
                    Expanded(
                      child: Text(
                        notice,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FMTypography.caption.copyWith(
                          color: c.secondaryLabel,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
