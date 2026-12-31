import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/loading_state.dart';
import '../../../core/video_cache.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/secure_screen.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'video_feed_bloc.dart';
import 'video_page.dart';

/// 세로로 넘겨 보는 영상 피드
class VideoFeedPage extends StatelessWidget {
  const VideoFeedPage({super.key, required this.scope, this.focusedFeedbackId});

  static Route<void> route({
    required FeedScope scope,
    String? initialVideoId,
    String? focusedFeedbackId,
  }) => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) => VideoFeedBloc(
        scope: scope,
        currentUserId: context.currentUserId,
        initialVideoId: initialVideoId,
        videos: context.read<VideoRepository>(),
        studies: context.read<StudyRepository>(),
      )..add(const VideoFeedStarted()),
      child: VideoFeedPage(scope: scope, focusedFeedbackId: focusedFeedbackId),
    ),
  );

  /// 할 일 목록이 쓰던 [bloc]을 그대로 이어서 재생한다.
  static Route<void> queueRoute(VideoFeedBloc bloc) => MaterialPageRoute(
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: const VideoFeedPage(scope: PendingFeed()),
    ),
  );

  final FeedScope scope;
  final String? focusedFeedbackId;

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.videoFeed,
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Theme(
        data: FMTheme.dark,
        child: Scaffold(
          backgroundColor: Colors.black,
          extendBodyBehindAppBar: true,
          // 키보드는 피드백 시트가 피한다. 뒤의 영상까지 줄어들지 않게 한다
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
          ),
          body: SecureScreen(
            child: BlocBuilder<VideoFeedBloc, VideoFeedState>(
              buildWhen: (previous, current) =>
                  previous.loading != current.loading ||
                  previous.pages != current.pages,
              builder: (context, state) => switch (state.loading) {
                Failed(:final error) => FMErrorView(
                  error: error,
                  onRetry: () => context.read<VideoFeedBloc>().add(
                    const VideoFeedRefreshed(),
                  ),
                ),
                Loaded() => Builder(
                  builder: (context) => RefreshIndicator(
                    // 투명한 앱바 아래에서 나타나게 한다
                    edgeOffset: MediaQuery.paddingOf(context).top,
                    onRefresh: () => context.read<VideoFeedBloc>().refresh(
                      VideoFeedRefreshed.new,
                    ),
                    child: state.pages.isEmpty
                        ? FMScrollableFill(child: _empty)
                        : _FeedPager(
                            initialIndex: state.currentIndex,
                            focusedFeedbackId: focusedFeedbackId,
                          ),
                  ),
                ),
                _ => const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget get _empty => switch (scope) {
    PendingFeed() => const FMEmptyState(
      icon: Icons.check_circle_outline,
      title: '모든 피드백을 완료했어요',
      description: '스터디원이 새 영상을 올리면 여기에 표시됩니다',
    ),
    StudyFeed() => const FMEmptyState(
      icon: Icons.videocam_outlined,
      title: '아직 영상이 없습니다',
      description: '스터디에 첫 영상을 올리고 피드백을 받아보세요',
    ),
  };
}

class _FeedPager extends StatefulWidget {
  const _FeedPager({required this.initialIndex, this.focusedFeedbackId});

  final int initialIndex;
  final String? focusedFeedbackId;

  @override
  State<_FeedPager> createState() => _FeedPagerState();
}

class _FeedPagerState extends State<_FeedPager> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late final _focusedVideoId = widget.focusedFeedbackId == null
      ? null
      : context.read<VideoFeedBloc>().state.pages[widget.initialIndex].id;

  @override
  void initState() {
    super.initState();
    _prefetchAfter(widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 다음 영상을 미리 받아 두어 넘기자마자 재생되게 한다.
  void _prefetchAfter(int index) {
    final pages = context.read<VideoFeedBloc>().state.pages;
    if (index + 1 < pages.length) {
      unawaited(context.read<VideoCache>().localUri(pages[index + 1].videoUrl));
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<VideoFeedBloc, VideoFeedState>(
        // 삭제·새로고침으로 자리가 바뀌면 페이저를 상태에 맞춘다
        listenWhen: (previous, current) => previous.pages != current.pages,
        listener: (context, state) {
          if (_controller.hasClients &&
              _controller.page?.round() != state.currentIndex) {
            _controller.jumpToPage(state.currentIndex);
          }
        },
        builder: (context, state) => PageView.builder(
          controller: _controller,
          scrollDirection: Axis.vertical,
          // 영상이 한 편뿐이어도 당겨서 새로고침할 수 있게 한다
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: state.pages.length,
          onPageChanged: (index) {
            context.read<VideoFeedBloc>().add(FeedPageChanged(index));
            _prefetchAfter(index);
          },
          itemBuilder: (_, index) {
            final video = state.pages[index];
            return VideoPage(
              key: ValueKey(video.id),
              video: video,
              isActive: index == state.currentIndex,
              focusedFeedbackId: video.id == _focusedVideoId
                  ? widget.focusedFeedbackId
                  : null,
            );
          },
        ),
      );
}
