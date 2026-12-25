import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/entities/report.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/mention_composer.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../report/report_sheet.dart';
import '../settings/my_activity_sheet.dart';
import '../study/study_form_views.dart';
import 'recruit_create_view.dart';
import 'recruit_detail_bloc.dart';
import 'recruit_list_bloc.dart';

const _blockMessage =
    '차단한 사용자의 모집 글과 댓글이 더 이상 보이지 않아요. 설정 > 차단한 사용자에서 해제할 수 있어요.';
const _alreadyReported = '이미 신고한 콘텐츠입니다';

class RecruitDetailPage extends StatefulWidget {
  const RecruitDetailPage({super.key});

  /// [list]에 변경 사항을 바로 반영한다.
  static Route<void> route(RecruitPost post, {required RecruitListBloc list}) =>
      MaterialPageRoute(
        builder: (_) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: list),
            BlocProvider(
              create: (context) => RecruitDetailBloc(
                post: post,
                currentUserId: context.currentUserId,
                recruit: context.read<RecruitRepository>(),
                studies: context.read<StudyRepository>(),
                blocks: context.read<BlockRepository>(),
                analytics: context.read<Analytics>(),
              )..add(const RecruitDetailStarted()),
            ),
          ],
          child: const RecruitDetailPage(),
        ),
      );

  @override
  State<RecruitDetailPage> createState() => _RecruitDetailPageState();
}

class _RecruitDetailPageState extends State<RecruitDetailPage> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _lastComment = GlobalKey();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onSubmitted() {
    _text.clear();
    _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_lastComment.currentContext case final row? when mounted) {
        Scrollable.ensureVisible(
          row,
          alignment: 0.8,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = context.read<RecruitListBloc>();
    return TrackedScreen(
      name: Screens.recruitDetail,
      child: MultiBlocListener(
        listeners: [
          BlocListener<RecruitDetailBloc, RecruitDetailState>(
            listenWhen: (previous, current) => previous.post != current.post,
            listener: (_, state) => list.add(RecruitPostUpdated(state.post)),
          ),
          BlocListener<RecruitDetailBloc, RecruitDetailState>(
            listenWhen: (previous, current) =>
                !previous.isDeleted && current.isDeleted,
            listener: (context, state) {
              Navigator.pop(context);
              list.add(RecruitPostDeleted(state.post.id));
            },
          ),
          BlocListener<RecruitDetailBloc, RecruitDetailState>(
            listenWhen: (previous, current) =>
                previous.blockedUserId != current.blockedUserId,
            listener: (context, state) {
              if (state.blockedUserId == state.post.authorId) {
                Navigator.pop(context);
              }
              list.add(RecruitAuthorBlocked(state.blockedUserId!));
            },
          ),
          BlocListener<RecruitDetailBloc, RecruitDetailState>(
            listenWhen: (previous, current) =>
                previous.submission != current.submission &&
                current.submission is Loaded<void>,
            listener: (_, _) => _onSubmitted(),
          ),
        ],
        child: BlocBuilder<RecruitDetailBloc, RecruitDetailState>(
          builder: (context, state) {
            final bloc = context.read<RecruitDetailBloc>();
            return Scaffold(
              appBar: AppBar(
                title: const Text('모집 글'),
                actions: [_PostMenu(state)],
              ),
              body: Column(
                children: [
                  Expanded(
                    child:
                        MessageListener<RecruitDetailBloc, RecruitDetailState>(
                          selector: (state) => state.message,
                          child: RefreshIndicator(
                            onRefresh: () =>
                                bloc.refresh(RecruitDetailRefreshed.new),
                            child: _content(state),
                          ),
                        ),
                  ),
                  MentionComposer(
                    controller: _text,
                    focusNode: _focus,
                    hint: '참여 문의를 남겨주세요',
                    maxLength: AppConstants.maxRecruitCommentLength,
                    isSubmitting: state.submission.isLoading,
                    replyingTo: state.replyTarget?.authorName,
                    onReplyCancelled: () =>
                        bloc.add(const RecruitReplyTargetChanged(null)),
                    onSubmit: (text) => bloc.add(RecruitCommentSubmitted(text)),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _content(RecruitDetailState state) => SingleChildScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.all(FMSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FMSpacing.md,
      children: [
        _Header(state.post),
        _InfoSection(state.post),
        _Section('스터디 소개', [
          SelectableText(state.post.description, style: FMTypography.feedBody),
        ]),
        if (state.isAuthor) _StudyRoomSection(state),
        if (state.canRequestJoin) _JoinSection(state),
        _ContactSection(state.post),
        _CommentSection(
          state,
          onReply: (comment) {
            context.read<RecruitDetailBloc>().add(
              RecruitReplyTargetChanged(comment),
            );
            _focus.requestFocus();
          },
          lastCommentKey: _lastComment,
        ),
      ],
    ),
  );
}

class _PostMenu extends StatelessWidget {
  const _PostMenu(this.state);

  final RecruitDetailState state;

  @override
  Widget build(BuildContext context) {
    if (state.isProcessing) {
      return const Padding(
        padding: EdgeInsets.all(FMSpacing.md),
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final bloc = context.read<RecruitDetailBloc>();
    final post = state.post;
    return PopupMenuButton<void>(
      tooltip: state.isAuthor ? '모집 글 관리' : '신고 및 차단',
      itemBuilder: (_) => state.isAuthor
          ? [
              PopupMenuItem(
                onTap: () async {
                  final edited = await Navigator.push(
                    context,
                    RecruitCreatePage.route(post: post),
                  );
                  if (edited != null && !bloc.isClosed) {
                    bloc.add(RecruitPostEdited(edited));
                  }
                },
                child: const Text('수정'),
              ),
              if (post.status == RecruitStatus.recruiting)
                PopupMenuItem(
                  onTap: () async {
                    if (await showConfirmDialog(
                      context,
                      title: '모집을 마감할까요?',
                      message: '마감 후에도 글과 댓글은 계속 볼 수 있어요.',
                      confirmTitle: '마감하기',
                      isDestructive: true,
                    )) {
                      bloc.add(const RecruitClosed());
                    }
                  },
                  child: const Text('모집 마감'),
                )
              else
                PopupMenuItem(
                  onTap: () async {
                    final now = DateTime.now();
                    final date = await showDatePicker(
                      context: context,
                      helpText: '새로운 모집 마감일을 설정해주세요.',
                      confirmText: '모집 재개',
                      initialDate: now.add(const Duration(days: 7)),
                      firstDate: now,
                      lastDate: DateTime(now.year + 5),
                    );
                    if (date == null || bloc.isClosed) return;
                    // 고른 날의 끝까지 모집한다 — 오늘을 골라도 바로 마감되지 않는다
                    bloc.add(
                      RecruitReopened(
                        DateTime(date.year, date.month, date.day, 23, 59, 59),
                      ),
                    );
                  },
                  child: const Text('모집 재개'),
                ),
              PopupMenuItem(
                onTap: () async {
                  if (await showConfirmDialog(
                    context,
                    title: '모집 글을 삭제할까요?',
                    message: '삭제하면 댓글을 포함한 모든 내용이 사라져요.',
                    confirmTitle: '삭제',
                    isDestructive: true,
                  )) {
                    bloc.add(const RecruitDeletionConfirmed());
                  }
                },
                child: const Text('삭제'),
              ),
            ]
          : [
              PopupMenuItem(
                onTap: () => reportContent(
                  context,
                  type: ReportTargetType.recruitPost,
                  targetId: post.id,
                  alreadyReportedMessage: _alreadyReported,
                ),
                child: const Text('신고'),
              ),
              PopupMenuItem(
                onTap: () => _block(context, post.authorId, post.authorName),
                child: const Text('작성자 차단'),
              ),
            ],
    );
  }
}

Future<void> _block(BuildContext context, String userId, String name) async {
  final bloc = context.read<RecruitDetailBloc>();
  if (await confirmBlock(context, name: name, message: _blockMessage)) {
    bloc.add(RecruitUserBlocked(userId: userId, name: name));
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FMCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FMSpacing.sm,
      children: [
        Text(title, style: FMTypography.headline),
        ...children,
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.post);

  final RecruitPost post;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final caption = FMTypography.caption.copyWith(color: c.secondaryLabel);
    final isRecruiting = post.isRecruiting();
    return FMCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: FMSpacing.sm,
        children: [
          Row(
            children: [
              FMTag(
                isRecruiting ? '모집 중' : '모집 마감',
                color: isRecruiting ? null : c.secondaryLabel,
              ),
              const SizedBox(width: FMSpacing.xs),
              if (post.isEdited) Text('수정됨', style: caption),
            ],
          ),
          Text(post.title, style: FMTypography.largeTitle),
          Row(
            children: [
              Expanded(
                child: FMUserProfileButton(
                  url: post.authorProfileUrl,
                  name: post.authorName,
                  userId: post.authorId,
                  onTap: () => showActivity(
                    context,
                    userId: post.authorId,
                    name: post.authorName,
                    imageUrl: post.authorProfileUrl,
                  ),
                ),
              ),
              Text(post.createdAt.relativeString, style: caption),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoSection extends StatelessWidget {
  const _InfoSection(this.post);

  final RecruitPost post;

  @override
  Widget build(BuildContext context) => _Section('모집 정보', [
    for (final (title, value) in [
      ('분야', post.field.displayText),
      ('진행 방식', post.meetingType.displayText),
      if (post.region?.nonBlankOrNull case final region?) ('활동 지역', region),
      ('활동 일정', post.schedule),
      (
        '활동 기간',
        post.endDate == null
            ? '${post.startDate.koreanFormatted} 시작 · 기간 미정'
            : '${post.startDate.koreanFormatted} ~ ${post.endDate!.koreanFormatted}',
      ),
      ('모집 인원', '${post.maxMembers}명'),
      ('모집 마감일', post.deadline.dotFormatted),
      ('참여 조건', post.requirement),
    ])
      MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 88,
              child: Text(
                title,
                style: FMTypography.feedBody.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ),
            Expanded(child: Text(value, style: FMTypography.feedBody)),
          ],
        ),
      ),
  ]);
}

class _DoneLabel extends StatelessWidget {
  const _DoneLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Icon(Icons.check_circle, color: FMColors.success, size: 20),
      const SizedBox(width: FMSpacing.xs),
      Text(text, style: FMTypography.authorName),
    ],
  );
}

class _StudyRoomSection extends StatelessWidget {
  const _StudyRoomSection(this.state);

  final RecruitDetailState state;

  @override
  Widget build(BuildContext context) {
    final count = state.interestedUserCount;
    if (state.post.studyId != null) {
      return _Section('스터디방', [
        const _DoneLabel('스터디방 준비 완료'),
        Text(
          '가입 신청이 오면 알림으로 알려드려요. 스터디 화면에서 승인하면 참여됩니다.',
          style: FMTypography.feedBody,
        ),
      ]);
    }
    return _Section('스터디방', [
      Text(
        count > 0 ? '$count명이 참여를 기다리고 있어요' : '참여자를 받을 방을 미리 준비하세요',
        style: FMTypography.authorName,
      ),
      Text('모집 글 정보를 그대로 사용해 빠르게 만들 수 있어요.', style: FMTypography.feedBody),
      FMButton(
        title: '스터디방 만들기',
        onPressed: () async {
          final bloc = context.read<RecruitDetailBloc>();
          final study = await Navigator.push(
            context,
            StudyCreatePage.route(recruitPost: state.post),
          );
          if (study != null && !bloc.isClosed) {
            bloc.add(RecruitDetailStudyCreated(study.id));
          }
        },
      ),
    ]);
  }
}

class _JoinSection extends StatelessWidget {
  const _JoinSection(this.state);

  final RecruitDetailState state;

  @override
  Widget build(
    BuildContext context,
  ) => _Section('스터디 참여', switch (state.joinRequest) {
    Loaded() => [
      const _DoneLabel('가입 신청 완료'),
      Text('방장이 확인하면 알림으로 알려드릴게요.', style: FMTypography.feedBody),
    ],
    Failed(:final error) => [Text(error.message, style: FMTypography.feedBody)],
    _ => [
      Text(
        '초대 코드 없이 바로 신청할 수 있어요. 방장이 승인하면 참여됩니다.',
        style: FMTypography.feedBody,
      ),
      FMButton(
        title: '가입 신청',
        isLoading: state.joinRequest.isLoading,
        onPressed: () =>
            context.read<RecruitDetailBloc>().add(const RecruitJoinRequested()),
      ),
    ],
  });
}

class _ContactSection extends StatelessWidget {
  const _ContactSection(this.post);

  final RecruitPost post;

  @override
  Widget build(BuildContext context) {
    final link = Uri.tryParse(post.linkUrl ?? '');
    // 다른 사용자가 입력한 값이므로 웹 주소만 연다
    final isWebLink =
        link != null && (link.isScheme('https') || link.isScheme('http'));
    return _Section('참여 방법', [
      Text(post.contactMethod, style: FMTypography.feedBody),
      if (isWebLink) ...[
        FMButton(
          title: '문의 링크 열기',
          icon: Icons.open_in_new,
          style: FMButtonStyle.secondary,
          onPressed: () async {
            if (!await launchUrl(link, mode: LaunchMode.externalApplication) &&
                context.mounted) {
              showToast(context, '링크를 열 수 없습니다', type: ToastType.error);
            }
          },
        ),
        Text(
          '외부 서비스로 이동해요. 개인정보 요구나 금전 요구에 주의하세요.',
          style: FMTypography.caption.copyWith(
            color: context.colors.secondaryLabel,
          ),
        ),
      ],
    ]);
  }
}

class _CommentSection extends StatelessWidget {
  const _CommentSection(
    this.state, {
    required this.onReply,
    required this.lastCommentKey,
  });

  final RecruitDetailState state;
  final ValueChanged<RecruitComment> onReply;
  final GlobalKey lastCommentKey;

  @override
  Widget build(BuildContext context) =>
      _Section('댓글 ${state.post.commentCount}', switch (state.comments) {
        Loaded(value: final comments) when comments.isEmpty => [
          Text('아직 댓글이 없어요. 참여 문의를 남겨보세요.', style: FMTypography.feedBody),
        ],
        Loaded(value: final comments) => [
          for (final root in comments.where((c) => !c.isReply)) ...[
            _row(context, root),
            for (final reply in comments.where((c) => c.parentId == root.id))
              Padding(
                padding: const EdgeInsets.only(left: FMSpacing.xl),
                child: _row(context, reply),
              ),
          ],
        ],
        Failed(:final error) => [
          Text(error.message, style: FMTypography.feedBody),
        ],
        _ => const [FMSkeleton(height: 80)],
      });

  Widget _row(BuildContext context, RecruitComment comment) {
    final bloc = context.read<RecruitDetailBloc>();
    final isMine = comment.authorId == state.currentUserId;
    return Column(
      key: comment.id == state.lastCommentId ? lastCommentKey : null,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                comment.authorName,
                overflow: TextOverflow.ellipsis,
                style: FMTypography.authorName,
              ),
            ),
            FMVerifiedBadge(userId: comment.authorId),
            if (comment.authorId == state.post.authorId) ...[
              const SizedBox(width: FMSpacing.xxs),
              const FMTag('모집자'),
            ],
            const SizedBox(width: FMSpacing.xs),
            Text(
              comment.createdAt.relativeString,
              style: FMTypography.caption.copyWith(
                color: context.colors.secondaryLabel,
              ),
            ),
            const Spacer(),
            // 내 답글에도 삭제 메뉴는 필요하므로 항상 보여준다
            PopupMenuButton<void>(
              tooltip: '댓글 메뉴',
              icon: const Icon(Icons.more_horiz, size: 20),
              itemBuilder: (_) => [
                if (!comment.isReply)
                  PopupMenuItem(
                    onTap: () => onReply(comment),
                    child: const Text('대댓글 작성'),
                  ),
                if (isMine)
                  PopupMenuItem(
                    onTap: () => bloc.add(RecruitCommentDeleted(comment.id)),
                    child: const Text('삭제'),
                  )
                else ...[
                  PopupMenuItem(
                    onTap: () => reportContent(
                      context,
                      type: ReportTargetType.recruitComment,
                      targetId: comment.id,
                      alreadyReportedMessage: _alreadyReported,
                    ),
                    child: const Text('신고'),
                  ),
                  PopupMenuItem(
                    onTap: () =>
                        _block(context, comment.authorId, comment.authorName),
                    child: const Text('사용자 차단'),
                  ),
                ],
              ],
            ),
          ],
        ),
        Text(comment.content, style: FMTypography.feedBody),
      ],
    );
  }
}
