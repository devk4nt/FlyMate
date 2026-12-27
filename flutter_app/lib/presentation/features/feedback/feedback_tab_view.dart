import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;

import '../../../core/extensions.dart';
import '../../../domain/entities/feedback.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/entities/report.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../quick_feedback/quick_feedback_blocs.dart';
import '../quick_feedback/quick_feedback_view.dart';
import '../report/report_sheet.dart';
import '../settings/my_activity_sheet.dart';
import '../video/video_feed_bloc.dart';
import '../video/video_feed_view.dart';
import 'feedback_edit_sheet.dart';
import 'feedback_list_bloc.dart';

enum _Segment { pending, received, given }

/// 피드백 탭: 할 일 · 받은 피드백 · 작성한 피드백
class FeedbackTabView extends StatefulWidget {
  const FeedbackTabView({super.key, required this.onFeedbackTapped});

  /// 피드백이 달린 영상을 연다.
  final ValueChanged<Feedback> onFeedbackTapped;

  @override
  State<FeedbackTabView> createState() => _FeedbackTabViewState();
}

class _FeedbackTabViewState extends State<FeedbackTabView> {
  var _segment = _Segment.pending;

  FeedbackListBloc _listBloc(
    BuildContext context,
    FeedbackDirection direction,
  ) => FeedbackListBloc(
    direction: direction,
    userId: context.currentUserId,
    feedbacks: context.read<FeedbackRepository>(),
    blocks: context.read<BlockRepository>(),
  )..add(const FeedbackListStarted());

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.feedbackManagement,
    child: BlocProvider(
      create: (context) => VideoFeedBloc(
        scope: const PendingFeed(),
        currentUserId: context.currentUserId,
        videos: context.read<VideoRepository>(),
        studies: context.read<StudyRepository>(),
      )..add(const VideoFeedStarted()),
      child: Scaffold(
        appBar: AppBar(title: const Text('피드백')),
        body: Column(
          children: [
            _segments(),
            Expanded(
              child: switch (_segment) {
                _Segment.pending => const _PendingList(),
                _Segment.received => MultiBlocProvider(
                  key: const ValueKey(_Segment.received),
                  providers: [
                    BlocProvider(
                      create: (context) =>
                          _listBloc(context, FeedbackDirection.received),
                    ),
                    BlocProvider(
                      create: (context) => QuickFeedbackBloc(
                        context.read<QuickFeedbackRepository>(),
                      )..add(const QuickFeedbackStarted()),
                    ),
                  ],
                  child: _FeedbackList(
                    direction: FeedbackDirection.received,
                    onTap: widget.onFeedbackTapped,
                  ),
                ),
                _Segment.given => BlocProvider(
                  key: const ValueKey(_Segment.given),
                  create: (context) =>
                      _listBloc(context, FeedbackDirection.given),
                  child: _FeedbackList(
                    direction: FeedbackDirection.given,
                    onTap: widget.onFeedbackTapped,
                  ),
                ),
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _segments() => Padding(
    padding: const EdgeInsets.fromLTRB(
      FMSpacing.md,
      FMSpacing.xs,
      FMSpacing.md,
      FMSpacing.xs,
    ),
    child: BlocSelector<VideoFeedBloc, VideoFeedState, int>(
      selector: (state) => state.queue.length,
      builder: (context, pendingCount) => SizedBox(
        width: double.infinity,
        child: SegmentedButton<_Segment>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: FMSpacing.xxs),
            textStyle: FMTypography.captionStrong,
          ),
          segments: [
            ButtonSegment(
              value: _Segment.pending,
              label: Text(
                pendingCount == 0 ? '할 일' : '할 일 $pendingCount',
                semanticsLabel: '할 일, 피드백할 영상 $pendingCount개',
              ),
            ),
            const ButtonSegment(
              value: _Segment.received,
              label: Text('받은 피드백'),
            ),
            const ButtonSegment(value: _Segment.given, label: Text('작성한 피드백')),
          ],
          selected: {_segment},
          onSelectionChanged: (selection) =>
              setState(() => _segment = selection.first),
        ),
      ),
    ),
  );
}

class _PendingList extends StatelessWidget {
  const _PendingList();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<VideoFeedBloc, VideoFeedState>(
        builder: (context, state) {
          final bloc = context.read<VideoFeedBloc>();
          return LoadingStateView(
            state: state.loading,
            onRetry: () => bloc.add(const VideoFeedRefreshed()),
            builder: (_) => RefreshIndicator(
              onRefresh: () => bloc.refresh(VideoFeedRefreshed.new),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FMSpacing.md),
                children: [
                  FMCard(
                    color: context.colors.supportSurface,
                    child: Row(
                      children: [
                        const FMPracticeSymbol(),
                        const SizedBox(width: FMSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('함께 만드는 피드백', style: FMTypography.headline),
                              Text(
                                '한마디가 다음 영상을 바꿔요',
                                style: FMTypography.caption.copyWith(
                                  color: context.colors.secondaryLabel,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: FMSpacing.sm),
                  if (state.queue.isEmpty)
                    const FMEmptyState(
                      icon: Icons.check_circle_outline,
                      title: '모든 피드백을 완료했어요',
                      description: '스터디원이 새 영상을 올리면 여기에 표시됩니다.',
                    ),
                  for (final video in state.queue)
                    Padding(
                      padding: const EdgeInsets.only(bottom: FMSpacing.sm),
                      child: FMFeedCell(
                        authorName: video.uploaderName,
                        authorId: video.uploaderId,
                        timeText: video.createdAt.relativeString,
                        thumbnailUrl: video.thumbnailUrl,
                        durationText: video.duration.minuteSecond,
                        title: video.title,
                        feedbackCount: video.feedbackCount,
                        onTap: () {
                          bloc.add(QueueVideoOpened(video.id));
                          Navigator.push(
                            context,
                            VideoFeedPage.queueRoute(bloc),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
}

class _FeedbackList extends StatelessWidget {
  const _FeedbackList({required this.direction, required this.onTap});

  final FeedbackDirection direction;
  final ValueChanged<Feedback> onTap;

  bool get _isReceived => direction == FeedbackDirection.received;

  @override
  Widget build(BuildContext context) =>
      MessageListener<FeedbackListBloc, FeedbackListState>(
        selector: (state) => state.message,
        child: BlocBuilder<FeedbackListBloc, FeedbackListState>(
          builder: (context, state) {
            final bloc = context.read<FeedbackListBloc>();
            return LoadingStateView(
              state: state.feedbacks,
              onRetry: () => bloc.add(const FeedbackListRefreshed()),
              builder: (feedbacks) => RefreshIndicator(
                onRefresh: () => Future.wait([
                  bloc.refresh(FeedbackListRefreshed.new),
                  if (_isReceived)
                    context.read<QuickFeedbackBloc>().refresh(
                      QuickFeedbackRefreshed.new,
                    ),
                ]),
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (_isReceived)
                      const SliverToBoxAdapter(child: _QuickFeedbackSection()),
                    if (_isReceived)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: FMSpacing.md,
                          ),
                          child: FMSectionHeader('스터디 피드백'),
                        ),
                      ),
                    if (feedbacks.isEmpty)
                      SliverToBoxAdapter(child: _empty)
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: FMSpacing.md,
                        ),
                        sliver: SliverList.builder(
                          itemCount: feedbacks.length + (state.hasMore ? 1 : 0),
                          itemBuilder: (_, index) => index == feedbacks.length
                              ? FMLoadMoreIndicator(
                                  onVisible: () => bloc.add(
                                    const FeedbackListNextPageRequested(),
                                  ),
                                )
                              : Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: FMSpacing.sm,
                                  ),
                                  child: _FeedbackCard(
                                    feedback: feedbacks[index],
                                    isReceived: _isReceived,
                                    onTap: () => onTap(feedbacks[index]),
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );

  Widget get _empty => _isReceived
      ? const FMEmptyState(
          icon: Icons.chat_bubble_outline,
          title: '아직 받은 피드백이 없어요',
          description: '영상을 올리면 멤버들의 응원과 조언을 받을 수 있어요.',
        )
      : const FMEmptyState(
          icon: Icons.edit_note,
          title: '아직 작성한 피드백이 없어요',
          description: '다른 멤버의 영상에서 따뜻한 첫 피드백을 남겨보세요.',
        );
}

/// 답변이 도착한 내 빠른 피드백 요청. 없거나 불러오지 못하면 자리를 차지하지 않는다.
class _QuickFeedbackSection extends StatelessWidget {
  const _QuickFeedbackSection();

  static const _previewCount = 3;

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<QuickFeedbackBloc, QuickFeedbackState>(
    builder: (context, state) {
      final dashboard = state.dashboard.valueOrNull;
      final answered = [
        for (final request
            in dashboard?.myRequests ?? const <QuickFeedbackRequest>[])
          if (dashboard!.reviewsFor(request.id).isNotEmpty) request,
      ];
      if (dashboard == null || answered.isEmpty) return const SizedBox.shrink();
      final bloc = context.read<QuickFeedbackBloc>();

      Widget row(BuildContext context, QuickFeedbackRequest request) =>
          QuickRequestRow(
            request: request,
            subtitle: '받은 답변 ${dashboard.reviewsFor(request.id).length}개',
            onTap: () => openQuickFeedbackRequest(
              context,
              request,
              dashboard,
              onReturn: () {
                if (!bloc.isClosed) bloc.add(const QuickFeedbackRefreshed());
              },
            ),
          );

      return Padding(
        padding: const EdgeInsets.fromLTRB(
          FMSpacing.md,
          0,
          FMSpacing.md,
          FMSpacing.md,
        ),
        child: Column(
          children: [
            FMSectionHeader(
              '빠른 피드백',
              trailing: answered.length > _previewCount
                  ? TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) => Scaffold(
                            appBar: AppBar(title: const Text('빠른 피드백 전체')),
                            body: ListView(
                              padding: const EdgeInsets.all(FMSpacing.md),
                              children: [
                                for (final request in answered)
                                  row(context, request),
                              ],
                            ),
                          ),
                        ),
                      ),
                      child: const Text('전체 보기'),
                    )
                  : null,
            ),
            for (final request in answered.take(_previewCount))
              row(context, request),
          ],
        ),
      );
    },
  );
}

enum _FeedbackMenu { edit, delete, report, reportUser, block }

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.feedback,
    required this.isReceived,
    required this.onTap,
  });

  final Feedback feedback;
  final bool isReceived;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = FMTypography.caption.copyWith(
      color: context.colors.secondaryLabel,
    );
    return FMCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FMUserProfileButton(
                  url: feedback.authorProfileUrl,
                  name: feedback.authorName,
                  userId: feedback.authorId,
                  onTap: () => showActivity(
                    context,
                    userId: feedback.authorId,
                    name: feedback.authorName,
                    imageUrl: feedback.authorProfileUrl,
                  ),
                ),
              ),
              Text(feedback.createdAt.relativeString, style: secondary),
              PopupMenuButton<_FeedbackMenu>(
                tooltip: '피드백 메뉴',
                onSelected: (item) => _onSelected(context, item),
                itemBuilder: (_) => [
                  if (isReceived) ...const [
                    PopupMenuItem(
                      value: _FeedbackMenu.report,
                      child: Text('피드백 신고'),
                    ),
                    PopupMenuItem(
                      value: _FeedbackMenu.reportUser,
                      child: Text('사용자 신고'),
                    ),
                    PopupMenuItem(
                      value: _FeedbackMenu.block,
                      child: Text('사용자 차단'),
                    ),
                  ] else ...const [
                    PopupMenuItem(
                      value: _FeedbackMenu.edit,
                      child: Text('수정하기'),
                    ),
                    PopupMenuItem(
                      value: _FeedbackMenu.delete,
                      child: Text('삭제하기'),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: FMSpacing.xs),
          FMMentionText(feedback.content, maxLines: 4),
          const SizedBox(height: FMSpacing.sm),
          Row(
            children: [
              FMTag(
                '영상 ${feedback.timestamp.minuteSecond}',
                icon: Icons.play_circle,
              ),
              const SizedBox(width: FMSpacing.sm),
              if (feedback.commentCount > 0)
                Text('답글 ${feedback.commentCount}', style: secondary),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _onSelected(BuildContext context, _FeedbackMenu item) async {
    final bloc = context.read<FeedbackListBloc>();
    switch (item) {
      case _FeedbackMenu.edit:
        final edited = await showFeedbackEdit(context, feedback);
        if (edited != null && !bloc.isClosed) {
          bloc.add(ListedFeedbackEdited(edited));
        }
      case _FeedbackMenu.delete:
        if (await showConfirmDialog(
          context,
          title: '피드백을 삭제할까요?',
          message: '삭제한 피드백과 답글은 복구할 수 없어요.',
          confirmTitle: '삭제하기',
          isDestructive: true,
        )) {
          bloc.add(ListedFeedbackDeleted(feedback.id));
        }
      case _FeedbackMenu.report:
        await reportContent(
          context,
          type: ReportTargetType.feedback,
          targetId: feedback.id,
        );
      case _FeedbackMenu.reportUser:
        await reportContent(
          context,
          type: ReportTargetType.user,
          targetId: feedback.authorId,
        );
      case _FeedbackMenu.block:
        if (await confirmBlock(context, name: feedback.authorName)) {
          bloc.add(
            ListedAuthorBlocked(
              userId: feedback.authorId,
              name: feedback.authorName,
            ),
          );
        }
    }
  }
}
