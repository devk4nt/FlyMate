import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/feedback.dart';
import '../../../domain/entities/report.dart';
import '../../../domain/entities/video.dart';
import '../../app/session_cubit.dart';
import '../../common/mention_composer.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../feedback/feedback_edit_sheet.dart';
import '../report/report_sheet.dart';
import '../settings/my_activity_sheet.dart';
import 'feedback_cues.dart';
import 'feedback_review_bar.dart';
import 'video_detail_bloc.dart';
import 'video_player_card.dart';
import 'video_session.dart';

/// 영상 위로 올라오는 피드백 시트. 바깥(영상)을 탭하면 닫힌다.
Future<void> showFeedbackSheet(
  BuildContext context, {
  required VideoDetailBloc bloc,
  required VideoSession session,
  required FeedbackCues cues,
  required ValueNotifier<double> height,
}) {
  bloc.add(const FeedbackSheetOpened());
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // 손잡이는 시트가 직접 그린다
    showDragHandle: false,
    barrierColor: Colors.transparent,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: TrackedScreen(
        name: Screens.videoFeedbackSheet,
        child: _FeedbackSheet(session: session, cues: cues, height: height),
      ),
    ),
  );
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({
    required this.session,
    required this.cues,
    required this.height,
  });

  final VideoSession session;
  final FeedbackCues cues;
  final ValueNotifier<double> height;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _text = MentionTextController();
  final _focus = FocusNode();
  final _focusedRowKey = GlobalKey();
  final _sheet = DraggableScrollableController();
  var _showsPendingOnly = false;

  static const _initialSize = 0.55;

  /// 키보드가 올라와도 목록이 보이도록 입력하는 동안 넓힌다
  static const _typingSize = 0.8;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
    _sheet.addListener(_reportHeight);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportHeight());
    _scrollToFocused();
  }

  void _reportHeight() {
    if (_sheet.isAttached) widget.height.value = _sheet.pixels;
  }

  void _onFocusChanged() {
    // 입력하는 동안 재생 위치가 흘러 다른 시점에 달리지 않게 멈춘다
    if (_focus.hasFocus) widget.session.pause();
    if (!_sheet.isAttached) return;
    final size = _focus.hasFocus ? _typingSize : _initialSize;
    if (_focus.hasFocus && _sheet.size >= size) return;
    unawaited(
      _sheet.animateTo(
        size,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _sheet.dispose();
    super.dispose();
  }

  void _scrollToFocused() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_focusedRowKey.currentContext case final row? when mounted) {
      Scrollable.ensureVisible(
        row,
        alignment: 0.2,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
      );
    }
  });

  void _onReplyTargetChanged(Feedback? target) {
    if (target == null) return _text.clear();
    _text.text = '@${target.authorName} ';
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    controller: _sheet,
    expand: false,
    initialChildSize: _initialSize,
    minChildSize: 0.3,
    maxChildSize: 0.95,
    builder: (context, scroll) => ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(FMRadius.sheet),
      ),
      // 토스트가 시트 뒤에 가려지지 않게 시트만의 메신저를 둔다
      child: ScaffoldMessenger(child: _body(context, scroll)),
    ),
  );

  Widget _body(BuildContext context, ScrollController scroll) =>
      MultiBlocListener(
        listeners: [
          BlocListener<VideoDetailBloc, VideoDetailState>(
            listenWhen: (previous, current) =>
                previous.replyTarget != current.replyTarget,
            listener: (_, state) => _onReplyTargetChanged(state.replyTarget),
          ),
          BlocListener<VideoDetailBloc, VideoDetailState>(
            listenWhen: (previous, current) =>
                previous.submission != current.submission &&
                current.submission is Loaded<void>,
            listener: (_, _) {
              _text.clear();
              _focus.unfocus();
            },
          ),
          BlocListener<VideoDetailBloc, VideoDetailState>(
            listenWhen: (previous, current) =>
                previous.focusedFeedbackId != current.focusedFeedbackId &&
                current.focusedFeedbackId != null,
            listener: (_, _) => _scrollToFocused(),
          ),
        ],
        child: Scaffold(
          backgroundColor: context.colors.background,
          body: MessageListener<VideoDetailBloc, VideoDetailState>(
            selector: (state) => state.message,
            child: BlocBuilder<VideoDetailBloc, VideoDetailState>(
              builder: (context, state) => Column(
                children: [
                  Expanded(
                    // 포커스한 줄로 스크롤하려면 화면 밖의 줄도 배치돼 있어야 해서 지연 생성을 쓰지 않는다
                    child: CustomScrollView(
                      controller: scroll,
                      slivers: [
                        PinnedHeaderSliver(
                          child: _header(context, state, scroll),
                        ),
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _content(context, state),
                          ),
                        ),
                      ],
                    ),
                  ),
                  MentionComposer(
                    controller: _text,
                    focusNode: _focus,
                    hint: '댓글을 입력하세요...',
                    maxLength: state.replyTarget == null
                        ? AppConstants.maxFeedbackLength
                        : AppConstants.maxCommentLength,
                    members: state.members,
                    isSubmitting: state.submission.isLoading,
                    replyingTo: state.replyTarget?.authorName,
                    onReplyCancelled: () => context.read<VideoDetailBloc>().add(
                      const ReplyTargetChanged(null),
                    ),
                    onSubmit: (content) => context.read<VideoDetailBloc>().add(
                      ComposerSubmitted(
                        content,
                        timestamp: widget.session.position,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  bool get _isUploader => context.read<VideoDetailBloc>().isUploader;

  /// 목록을 넘겨도 남는 부분 — 손잡이, 개수, 위쪽 영상의 재생 조작
  Widget _header(
    BuildContext context,
    VideoDetailState state,
    ScrollController scroll,
  ) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.background,
      // 소수점 위치에서 가장자리로 뒤쪽 글자가 비치지 않게 1픽셀 넓혀 칠한다
      boxShadow: [BoxShadow(color: context.colors.background, spreadRadius: 1)],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          margin: const EdgeInsets.only(top: FMSpacing.xs),
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: context.colors.border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            FMSpacing.md,
            FMSpacing.xs,
            FMSpacing.md,
            0,
          ),
          child: Row(
            children: [
              Text('피드백 ${state.feedbackCount}', style: FMTypography.headline),
              const Spacer(),
              if (_isUploader && state.received.isNotEmpty)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '미확인 ${state.pendingCount}',
                    style: FMTypography.captionStrong,
                  ),
                  selected: _showsPendingOnly,
                  onSelected: (value) {
                    setState(() => _showsPendingOnly = value);
                    scroll.jumpTo(0);
                  },
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            left: FMSpacing.xxs,
            right: FMSpacing.md,
          ),
          child: ListenableBuilder(
            listenable: widget.session,
            builder: (_, _) => Row(
              children: [
                IconButton(
                  tooltip: widget.session.isPlaying ? '일시정지' : '재생',
                  color: context.colors.label,
                  onPressed: widget.session.togglePlay,
                  icon: Icon(
                    widget.session.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                ),
                Expanded(
                  child: VideoSeekBar(
                    session: widget.session,
                    feedbacks: state.feedbacks.valueOrNull ?? const [],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _content(BuildContext context, VideoDetailState state) => [
    if (!_isUploader) _VideoNotes(state.video),
    LoadingStateView(
      state: state.feedbacks,
      onRetry: () =>
          context.read<VideoDetailBloc>().add(const VideoDetailStarted()),
      loading: const Padding(
        padding: EdgeInsets.all(FMSpacing.md),
        child: Column(
          spacing: FMSpacing.sm,
          children: [
            FMSkeleton(height: 84),
            FMSkeleton(height: 84),
            FMSkeleton(height: 84),
          ],
        ),
      ),
      builder: (feedbacks) {
        if (feedbacks.isEmpty) {
          return _isUploader
              ? const FMEmptyState(
                  icon: Icons.chat_bubble_outline,
                  title: '아직 받은 피드백이 없어요',
                  description: '피드백이 도착하면 알림으로 알려드릴게요',
                )
              : const FMEmptyState(
                  icon: Icons.chat_bubble_outline,
                  title: '아직 피드백이 없습니다',
                  description: '첫 번째 댓글을 남겨보세요',
                );
        }
        final shown = _showsPendingOnly
            ? state.received.where((f) => !f.isAcknowledged).toList()
            : feedbacks;
        if (shown.isEmpty) {
          return const FMEmptyState(
            icon: Icons.check_circle_outline,
            title: '받은 피드백을 모두 확인했어요',
            description: '미확인을 다시 누르면 전체 피드백이 보여요',
          );
        }
        return ListenableBuilder(
          listenable: widget.cues,
          builder: (_, _) => Column(
            children: [
              for (final feedback in shown)
                _FeedbackRow(
                  key: feedback.id == state.focusedFeedbackId
                      ? _focusedRowKey
                      : ValueKey(feedback.id),
                  feedback: feedback,
                  state: state,
                  isPlaying: feedback.id == widget.cues.active?.id,
                ),
            ],
          ),
        );
      },
    ),
    // 내가 부탁한 내용은 받은 피드백 아래에 참고로 둔다
    if (_isUploader)
      Padding(
        padding: const EdgeInsets.only(top: FMSpacing.md),
        child: _VideoNotes(state.video),
      ),
  ];
}

class _VideoNotes extends StatelessWidget {
  const _VideoNotes(this.video);

  final Video video;

  @override
  Widget build(BuildContext context) {
    final notes = [
      if (video.focusPoints?.nonBlankOrNull case final text?)
        (Icons.center_focus_strong, '촬영 포인트', text),
      if (video.feedbackRequest?.nonBlankOrNull case final text?)
        (Icons.question_answer, '피드백 요청', text),
    ];
    if (notes.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.fromLTRB(
        FMSpacing.md,
        0,
        FMSpacing.md,
        FMSpacing.sm,
      ),
      padding: const EdgeInsets.all(FMSpacing.sm),
      decoration: BoxDecoration(
        color: c.supportSurface,
        borderRadius: BorderRadius.circular(FMRadius.md),
      ),
      child: Column(
        spacing: FMSpacing.sm,
        children: [
          for (final (icon, title, text) in notes)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 16, color: c.supportAccent),
                const SizedBox(width: FMSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: FMTypography.captionStrong),
                      Text(text, style: FMTypography.feedBody),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

enum _FeedbackMenu { edit, delete, reportUser, block }

class _FeedbackRow extends StatelessWidget {
  const _FeedbackRow({
    super.key,
    required this.feedback,
    required this.state,
    required this.isPlaying,
  });

  final Feedback feedback;
  final VideoDetailState state;

  /// 위쪽 영상이 이 피드백의 장면을 지나는 중인지
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bloc = context.read<VideoDetailBloc>();
    final isExpanded = state.expandedIds.contains(feedback.id);
    final secondary = FMTypography.caption.copyWith(color: c.secondaryLabel);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      color: feedback.id == state.focusedFeedbackId || isPlaying
          ? c.secondaryBackground
          : Colors.transparent,
      padding: const EdgeInsets.fromLTRB(FMSpacing.md, FMSpacing.xs, 0, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: FMSpacing.xs),
            child: Semantics(
              button: true,
              label: '${feedback.authorName}님 활동 보기',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => showActivity(
                  context,
                  userId: feedback.authorId,
                  name: feedback.authorName,
                  imageUrl: feedback.authorProfileUrl,
                ),
                child: FMProfileImage(
                  url: feedback.authorProfileUrl,
                  name: feedback.authorName,
                ),
              ),
            ),
          ),
          const SizedBox(width: FMSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              feedback.authorName,
                              overflow: TextOverflow.ellipsis,
                              style: FMTypography.authorName,
                            ),
                          ),
                          FMVerifiedBadge(userId: feedback.authorId),
                          const SizedBox(width: FMSpacing.xs),
                          Text(
                            feedback.createdAt.relativeString,
                            style: secondary,
                          ),
                        ],
                      ),
                    ),
                    _menu(context, bloc),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: FMSpacing.md),
                  child: FMMentionText(feedback.content),
                ),
                // 글자를 크게 쓰면 다음 줄로 넘긴다
                Wrap(
                  spacing: FMSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      // 강조된 줄의 회색 면 위에서도 칩이 갈리게 한다
                      color: WidgetStatePropertyAll(c.border),
                      avatar: Icon(
                        Icons.play_circle,
                        size: FMSizing.iconSm,
                        color: c.accent,
                      ),
                      label: Text(
                        feedback.timestamp.minuteSecond,
                        semanticsLabel:
                            '${feedback.timestamp.minuteSecond} 장면 재생',
                        style: FMTypography.captionStrong,
                      ),
                      onPressed: () => bloc.add(FeedbackSeeked(feedback)),
                    ),
                    _acknowledgement(context, bloc),
                    TextButton(
                      onPressed: () => bloc.add(ReplyTargetChanged(feedback)),
                      child: Text('답글', style: FMTypography.captionStrong),
                    ),
                  ],
                ),
                if (feedback.commentCount > 0)
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => bloc.add(RepliesToggled(feedback.id)),
                    child: Text(
                      isExpanded ? '답글 숨기기' : '답글 ${feedback.commentCount}개 보기',
                      style: FMTypography.captionStrong.copyWith(
                        color: c.secondaryLabel,
                      ),
                    ),
                  ),
                if (isExpanded) _Replies(state.replies[feedback.id]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _acknowledgement(BuildContext context, VideoDetailBloc bloc) {
    final isAcknowledged = feedback.isAcknowledged;
    if (bloc.isUploader && feedback.authorId != context.currentUserId) {
      return AcknowledgeButton(
        feedback: feedback,
        onPressed: () => bloc.add(AcknowledgementToggled(feedback)),
      );
    }
    if (!isAcknowledged) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: FMSpacing.xs),
      child: FMTag('확인함', color: context.colors.success, icon: Icons.check),
    );
  }

  Widget _menu(BuildContext context, VideoDetailBloc bloc) {
    final isMine = feedback.authorId == context.currentUserId;
    return PopupMenuButton<_FeedbackMenu>(
      tooltip: '피드백 메뉴',
      icon: const Icon(Icons.more_horiz, size: 20),
      onSelected: (item) => _onMenuSelected(context, bloc, item),
      itemBuilder: (_) => [
        if (isMine) ...const [
          PopupMenuItem(value: _FeedbackMenu.edit, child: Text('수정하기')),
          PopupMenuItem(value: _FeedbackMenu.delete, child: Text('삭제하기')),
        ] else ...const [
          PopupMenuItem(value: _FeedbackMenu.reportUser, child: Text('사용자 신고')),
          PopupMenuItem(value: _FeedbackMenu.block, child: Text('사용자 차단')),
        ],
      ],
    );
  }

  Future<void> _onMenuSelected(
    BuildContext context,
    VideoDetailBloc bloc,
    _FeedbackMenu item,
  ) async {
    switch (item) {
      case _FeedbackMenu.edit:
        final edited = await showFeedbackEdit(context, feedback);
        if (edited != null) bloc.add(FeedbackEdited(edited));
      case _FeedbackMenu.delete:
        if (await showConfirmDialog(
          context,
          title: '피드백을 삭제할까요?',
          message: '삭제한 피드백과 답글은 복구할 수 없어요.',
          confirmTitle: '삭제하기',
          isDestructive: true,
        )) {
          bloc.add(FeedbackDeleted(feedback.id));
        }
      case _FeedbackMenu.reportUser:
        await reportContent(
          context,
          type: ReportTargetType.user,
          targetId: feedback.authorId,
        );
      case _FeedbackMenu.block:
        if (await confirmBlock(context, name: feedback.authorName)) {
          bloc.add(
            FeedbackAuthorBlocked(
              userId: feedback.authorId,
              name: feedback.authorName,
            ),
          );
        }
    }
  }
}

class _Replies extends StatelessWidget {
  const _Replies(this.replies);

  final LoadingState<List<FeedbackComment>>? replies;

  @override
  Widget build(BuildContext context) {
    final style = FMTypography.caption.copyWith(
      color: context.colors.secondaryLabel,
    );
    return switch (replies) {
      Loaded(value: final comments) when comments.isEmpty => Text(
        '아직 답글이 없습니다',
        style: style,
      ),
      Loaded(value: final comments) => Column(
        children: [for (final comment in comments) _row(context, comment)],
      ),
      Failed() => Text('답글을 불러오지 못했습니다', style: style),
      _ => const Padding(
        padding: EdgeInsets.all(FMSpacing.xs),
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    };
  }

  Widget _row(BuildContext context, FeedbackComment comment) => Padding(
    padding: const EdgeInsets.only(bottom: FMSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FMProfileImage(
          url: comment.authorProfileUrl,
          name: comment.authorName,
          size: 24,
        ),
        const SizedBox(width: FMSpacing.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      comment.authorName,
                      overflow: TextOverflow.ellipsis,
                      style: FMTypography.captionStrong,
                    ),
                  ),
                  FMVerifiedBadge(userId: comment.authorId),
                  const SizedBox(width: FMSpacing.xs),
                  Text(
                    comment.createdAt.relativeString,
                    style: FMTypography.caption2.copyWith(
                      color: context.colors.secondaryLabel,
                    ),
                  ),
                ],
              ),
              FMMentionText(comment.content),
            ],
          ),
        ),
        if (comment.authorId == context.currentUserId)
          IconButton(
            tooltip: '답글 삭제',
            iconSize: 18,
            onPressed: () =>
                context.read<VideoDetailBloc>().add(ReplyDeleted(comment)),
            icon: const Icon(Icons.delete_outline),
          ),
      ],
    ),
  );
}
