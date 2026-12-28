import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:video_player/video_player.dart';

import '../../../core/extensions.dart';
import '../../../core/video_cache.dart';
import '../../../domain/entities/feedback.dart';
import '../../../domain/entities/video.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'feedback_cues.dart';
import 'feedback_review_bar.dart';
import 'feedback_sheet.dart';
import 'video_detail_bloc.dart';
import 'video_feed_bloc.dart';
import 'video_player_card.dart';
import 'video_session.dart';

/// 피드의 영상 한 편. 활성 페이지일 때만 재생한다.
class VideoPage extends StatelessWidget {
  const VideoPage({
    super.key,
    required this.video,
    required this.isActive,
    this.focusedFeedbackId,
  });

  final Video video;
  final bool isActive;
  final String? focusedFeedbackId;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) => VideoDetailBloc(
      video: video,
      focusedFeedbackId: focusedFeedbackId,
      currentUserId: context.currentUserId,
      feedbacks: context.read<FeedbackRepository>(),
      comments: context.read<FeedbackCommentRepository>(),
      studies: context.read<StudyRepository>(),
      videos: context.read<VideoRepository>(),
      blocks: context.read<BlockRepository>(),
      analytics: context.read<Analytics>(),
    )..add(const VideoDetailStarted()),
    child: _VideoPageBody(
      isActive: isActive,
      opensFeedback: focusedFeedbackId != null,
    ),
  );
}

class _VideoPageBody extends StatefulWidget {
  const _VideoPageBody({required this.isActive, required this.opensFeedback});

  final bool isActive;
  final bool opensFeedback;

  @override
  State<_VideoPageBody> createState() => _VideoPageBodyState();
}

class _VideoPageBodyState extends State<_VideoPageBody> {
  late final _bloc = context.read<VideoDetailBloc>();
  late final _session = VideoSession(
    url: _bloc.state.video.videoUrl,
    cache: context.read<VideoCache>(),
    fallbackDuration: _bloc.state.video.duration,
  );
  late final _cues = FeedbackCues(_session);

  /// 피드백 시트가 화면에서 차지하는 높이. 닫혀 있으면 0
  final _sheetHeight = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    if (widget.opensFeedback) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFeedback());
    } else if (widget.isActive) {
      _session.play();
    }
  }

  @override
  void didUpdateWidget(_VideoPageBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) return;
    // 빌드 중에 리스너를 깨우지 않도록 다음 프레임에 재생 상태를 바꾼다
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.isActive ? _session.play() : _session.pause();
    });
  }

  @override
  void dispose() {
    _cues.dispose();
    _session.dispose();
    _sheetHeight.dispose();
    super.dispose();
  }

  Future<void> _openFeedback([Feedback? feedback]) async {
    if (!mounted) return;
    _session.pause();
    if (feedback != null) _bloc.add(FeedbackFocused(feedback));
    await showFeedbackSheet(
      context,
      bloc: _bloc,
      session: _session,
      cues: _cues,
      height: _sheetHeight,
    );
    if (mounted) _sheetHeight.value = 0;
  }

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<VideoDetailBloc, VideoDetailState>(
        listenWhen: (previous, current) =>
            !identical(previous.seekRequest, current.seekRequest),
        listener: (_, state) {
          if (widget.isActive) _cues.jumpTo(state.seekRequest!.feedback);
        },
      ),
      BlocListener<VideoDetailBloc, VideoDetailState>(
        listenWhen: (previous, current) =>
            previous.feedbacks != current.feedbacks,
        listener: (_, state) => _cues.feedbacks = _bloc.isUploader
            ? state.received
            : state.feedbacks.valueOrNull ?? const [],
      ),
      BlocListener<VideoDetailBloc, VideoDetailState>(
        listenWhen: (previous, current) =>
            previous.lastCreated != current.lastCreated,
        listener: (context, state) => context.read<VideoFeedBloc>().add(
          VideoFeedbackWritten(state.video.id),
        ),
      ),
      BlocListener<VideoDetailBloc, VideoDetailState>(
        listenWhen: (_, current) => current.isVideoDeleted,
        listener: (context, state) =>
            context.read<VideoFeedBloc>().add(FeedVideoDeleted(state.video.id)),
      ),
      BlocListener<VideoDetailBloc, VideoDetailState>(
        listenWhen: (previous, current) =>
            !identical(previous.message, current.message) &&
            current.message != null,
        listener: (context, state) {
          // 시트가 열려 있으면 시트가 직접 보여준다
          if (ModalRoute.of(context)?.isCurrent ?? true) {
            showToast(context, state.message!.text, type: state.message!.type);
          }
        },
      ),
    ],
    child: BlocBuilder<VideoDetailBloc, VideoDetailState>(
      builder: (context, state) => Semantics(
        container: true,
        label: '${state.video.uploaderName}님의 영상, ${state.video.title}',
        child: Stack(
          fit: StackFit.expand,
          children: [
            _backdrop(state.video),
            ValueListenableBuilder(
              valueListenable: _sheetHeight,
              builder: (context, height, child) => AnimatedPadding(
                duration: _motion(context),
                curve: Curves.easeOut,
                padding: _playerPadding(context, height),
                child: child,
              ),
              child: _player(),
            ),
            ValueListenableBuilder(
              valueListenable: _sheetHeight,
              builder: (context, height, child) => IgnorePointer(
                ignoring: height > 0,
                child: AnimatedOpacity(
                  duration: _motion(context),
                  opacity: height > 0 ? 0 : 1,
                  child: child,
                ),
              ),
              child: _overlay(context, state),
            ),
          ],
        ),
      ),
    ),
  );

  static Duration _motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);

  /// 시트가 열려 있는 동안 영상을 시트 위 남은 자리로 옮긴다.
  static EdgeInsets _playerPadding(BuildContext context, double sheetHeight) {
    if (sheetHeight == 0) return EdgeInsets.zero;
    // Scaffold가 앱바 몫을 더하거나 빼기 전의 노치 높이
    final top = MediaQueryData.fromView(View.of(context)).viewPadding.top;
    final available = MediaQuery.sizeOf(context).height - top;
    // 시트를 끝까지 올려도 영상이 사라지지 않게 최소 높이를 남긴다
    return EdgeInsets.only(
      top: top,
      bottom: sheetHeight.clamp(0, available * 0.8),
    );
  }

  Widget _overlay(BuildContext context, VideoDetailState state) => Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.center,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black87],
            ),
          ),
        ),
      ),
      SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              FMSpacing.md,
              0,
              FMSpacing.xs,
              0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: _info(context, state)),
                    _actionRail(context, state),
                  ],
                ),
                if (_bloc.isUploader && state.received.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(
                      top: FMSpacing.xs,
                      right: FMSpacing.xs,
                    ),
                    child: FeedbackReviewBar(
                      cues: _cues,
                      state: state,
                      onOpen: _openFeedback,
                      onAcknowledge: (feedback) =>
                          _bloc.add(AcknowledgementToggled(feedback)),
                    ),
                  ),
                ListenableBuilder(
                  listenable: _session,
                  builder: (_, _) => VideoSeekBar(
                    session: _session,
                    feedbacks: state.feedbacks.valueOrNull ?? const [],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _backdrop(Video video) {
    final url = video.thumbnailUrl;
    if (url == null) return const ColoredBox(color: Colors.black);
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        color: Colors.black54,
        colorBlendMode: BlendMode.darken,
        errorWidget: (_, _, _) => const ColoredBox(color: Colors.black),
      ),
    );
  }

  Widget _player() => ListenableBuilder(
    listenable: _session,
    builder: (_, _) {
      final controller = _session.controller;
      if (_session.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '영상을 불러올 수 없습니다',
                style: FMTypography.headline.copyWith(color: Colors.white),
              ),
              TextButton(onPressed: _session.load, child: const Text('다시 시도')),
            ],
          ),
        );
      }
      return Semantics(
        button: true,
        label: _session.isPlaying ? '일시정지' : '재생',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _session.togglePlay,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (controller != null)
                AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                )
              else
                const CircularProgressIndicator(color: Colors.white),
              if (controller != null && !_session.isPlaying)
                // 시트가 열려 있으면 시트의 재생 버튼을 쓴다
                ValueListenableBuilder(
                  valueListenable: _sheetHeight,
                  builder: (_, height, child) =>
                      Visibility(visible: height == 0, child: child!),
                  child: Icon(
                    Icons.play_arrow,
                    size: 72,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _info(BuildContext context, VideoDetailState state) {
    final video = state.video;
    final body = FMTypography.feedBody.copyWith(color: Colors.white70);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: FMSpacing.xxs,
      children: [
        if (state.hasFeedbackFrom(context.currentUserId))
          const FMTag('피드백 완료', color: Colors.white, icon: Icons.check),
        Row(
          children: [
            Flexible(
              child: Text(
                video.uploaderName,
                overflow: TextOverflow.ellipsis,
                style: FMTypography.authorName.copyWith(color: Colors.white),
              ),
            ),
            FMVerifiedBadge(userId: video.uploaderId),
            const SizedBox(width: FMSpacing.xs),
            Text(
              video.createdAt.relativeString,
              style: FMTypography.caption.copyWith(color: Colors.white70),
            ),
          ],
        ),
        Text(
          video.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: FMTypography.headline.copyWith(color: Colors.white),
        ),
        // 부탁한 내용은 봐 줄 사람에게만 필요하다. 내 영상에서는 받은 피드백에 자리를 내준다
        if (!_bloc.isUploader)
          for (final note in [video.focusPoints, video.feedbackRequest])
            if (note?.nonBlankOrNull case final text?)
              Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: body,
              ),
      ],
    );
  }

  Widget _actionRail(BuildContext context, VideoDetailState state) => Column(
    children: [
      Semantics(
        button: true,
        label: '피드백 ${state.feedbackCount}개 보기',
        excludeSemantics: true,
        child: InkWell(
          onTap: _openFeedback,
          child: Padding(
            padding: const EdgeInsets.all(FMSpacing.xs),
            child: Column(
              children: [
                const Icon(Icons.chat_bubble, size: 28, color: Colors.white),
                Text(
                  '${state.feedbackCount}',
                  style: FMTypography.captionStrong.copyWith(
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ListenableBuilder(
        listenable: _session,
        builder: (_, _) => IconButton(
          tooltip: _session.isMuted ? '소리 켜기' : '소리 끄기',
          color: Colors.white,
          onPressed: _session.toggleMute,
          icon: Icon(_session.isMuted ? Icons.volume_off : Icons.volume_up),
        ),
      ),
      if (state.video.uploaderId == context.currentUserId)
        PopupMenuButton<void>(
          tooltip: '내 영상 관리 메뉴',
          iconColor: Colors.white,
          icon: const Icon(Icons.more_horiz),
          itemBuilder: (_) => [
            PopupMenuItem(onTap: _confirmDelete, child: const Text('영상 삭제')),
          ],
        ),
    ],
  );

  Future<void> _confirmDelete() async {
    if (await showConfirmDialog(
      context,
      title: '영상을 삭제할까요?',
      message: '영상에 달린 피드백과 답글도 함께 삭제되며 복구할 수 없어요.',
      confirmTitle: '삭제하기',
      isDestructive: true,
    )) {
      _bloc.add(const VideoDeleteConfirmed());
    }
  }
}
