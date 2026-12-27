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
import 'video_detail_bloc.dart';
import 'video_session.dart';

/// 영상 위로 올라오는 피드백 시트. 바깥(영상)을 탭하면 닫힌다.
Future<void> showFeedbackSheet(
  BuildContext context, {
  required VideoDetailBloc bloc,
  required VideoSession session,
}) {
  bloc.add(const FeedbackSheetOpened());
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: Colors.transparent,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: TrackedScreen(
        name: Screens.videoFeedbackSheet,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.3,
          maxChildSize: 0.95,
          builder: (_, controller) => ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(FMRadius.sheet),
            ),
            // 토스트가 시트 뒤에 가려지지 않게 시트만의 메신저를 둔다
            child: ScaffoldMessenger(
              child: _FeedbackSheet(controller: controller, session: session),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({required this.controller, required this.session});

  final ScrollController controller;
  final VideoSession session;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _text = MentionTextController();
  final _focus = FocusNode();
  final _focusedRowKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _scrollToFocused();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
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
  Widget build(BuildContext context) => MultiBlocListener(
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
                child: SingleChildScrollView(
                  controller: widget.controller,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _content(context, state),
                  ),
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

  List<Widget> _content(BuildContext context, VideoDetailState state) => [
    Center(
      child: Container(
        margin: const EdgeInsets.only(top: FMSpacing.xs),
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: context.colors.border,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    ),
    Padding(
      padding: const EdgeInsets.all(FMSpacing.md),
      child: Text('피드백 ${state.feedbackCount}', style: FMTypography.headline),
    ),
    _VideoNotes(state.video),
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
      builder: (feedbacks) => feedbacks.isEmpty
          ? const FMEmptyState(
              icon: Icons.chat_bubble_outline,
              title: '아직 피드백이 없습니다',
              description: '첫 번째 댓글을 남겨보세요',
            )
          : Column(
              children: [
                for (final feedback in feedbacks)
                  _FeedbackRow(
                    key: feedback.id == state.focusedFeedbackId
                        ? _focusedRowKey
                        : ValueKey(feedback.id),
                    feedback: feedback,
                    state: state,
                  ),
              ],
            ),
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
  const _FeedbackRow({super.key, required this.feedback, required this.state});

  final Feedback feedback;
  final VideoDetailState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bloc = context.read<VideoDetailBloc>();
    final isExpanded = state.expandedIds.contains(feedback.id);
    final secondary = FMTypography.caption.copyWith(color: c.secondaryLabel);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      color: feedback.id == state.focusedFeedbackId
          ? c.accent.withValues(alpha: 0.12)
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
                    Flexible(
                      child: Text(
                        feedback.authorName,
                        overflow: TextOverflow.ellipsis,
                        style: FMTypography.authorName,
                      ),
                    ),
                    FMVerifiedBadge(userId: feedback.authorId),
                    const SizedBox(width: FMSpacing.xs),
                    Text(feedback.createdAt.relativeString, style: secondary),
                    const Spacer(),
                    _menu(context, bloc),
                  ],
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.play_circle, size: 16, color: c.accent),
                  label: Text(
                    feedback.timestamp.minuteSecond,
                    semanticsLabel:
                        '${feedback.timestamp.minuteSecond} 시점으로 이동',
                    style: FMTypography.captionStrong,
                  ),
                  onPressed: () => bloc.add(FeedbackSeeked(feedback)),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: FMSpacing.md),
                  child: FMMentionText(feedback.content),
                ),
                Row(
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => bloc.add(ReplyTargetChanged(feedback)),
                      child: Text('답글', style: FMTypography.captionStrong),
                    ),
                    _acknowledgement(context, bloc),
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
      return TextButton.icon(
        onPressed: () => bloc.add(AcknowledgementToggled(feedback)),
        icon: Icon(
          isAcknowledged ? Icons.check_circle : Icons.check_circle_outline,
          size: 16,
          color: isAcknowledged ? context.colors.success : null,
        ),
        label: Text(
          '확인',
          semanticsLabel: isAcknowledged ? '확인 표시 해제' : '피드백 확인 표시',
          style: FMTypography.captionStrong,
        ),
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
