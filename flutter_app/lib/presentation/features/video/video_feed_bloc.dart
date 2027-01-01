import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/video.dart';
import '../../../domain/repositories/repositories.dart';

/// 피드 범위
sealed class FeedScope extends Equatable {
  const FeedScope();

  @override
  List<Object?> get props => const [];
}

/// 내 스터디원 영상 중 아직 피드백하지 않은 것 (오래된 순, 할 일 큐)
final class PendingFeed extends FeedScope {
  const PendingFeed();
}

/// 특정 스터디의 전체 영상 (최신순)
final class StudyFeed extends FeedScope {
  const StudyFeed(this.studyId);
  final String studyId;

  @override
  List<Object?> get props => [studyId];
}

sealed class VideoFeedEvent {
  const VideoFeedEvent();
}

final class VideoFeedStarted extends VideoFeedEvent {
  const VideoFeedStarted();
}

final class VideoFeedRefreshed extends VideoFeedEvent {
  const VideoFeedRefreshed([this.done]);
  final Completer<void>? done;
}

final class FeedPageChanged extends VideoFeedEvent {
  const FeedPageChanged(this.index);
  final int index;
}

/// 할 일 목록에서 영상을 골라 재생 화면을 연다.
final class QueueVideoOpened extends VideoFeedEvent {
  const QueueVideoOpened(this.videoId);
  final String videoId;
}

final class VideoFeedbackWritten extends VideoFeedEvent {
  const VideoFeedbackWritten(this.videoId);
  final String videoId;
}

final class FeedVideoDeleted extends VideoFeedEvent {
  const FeedVideoDeleted(this.videoId);
  final String videoId;
}

class VideoFeedState extends Equatable {
  const VideoFeedState({
    this.loading = const Idle(),
    this.pages = const [],
    this.queue = const [],
    this.currentIndex = 0,
    this.cursor,
    this.hasMore = false,
    this.isLoadingMore = false,
  });

  final LoadingState<void> loading;

  /// 재생 화면의 페이지. 피드백을 마쳐도 세션 동안 유지해 페이저가 튀지 않게 한다.
  final List<Video> pages;

  /// 할 일 목록에 보이는 영상
  final List<Video> queue;
  final int currentIndex;
  final DateTime? cursor;
  final bool hasMore;
  final bool isLoadingMore;

  VideoFeedState copyWith({
    LoadingState<void>? loading,
    List<Video>? pages,
    List<Video>? queue,
    int? currentIndex,
    DateTime? cursor,
    bool? hasMore,
    bool? isLoadingMore,
  }) => VideoFeedState(
    loading: loading ?? this.loading,
    pages: pages ?? this.pages,
    queue: queue ?? this.queue,
    currentIndex: currentIndex ?? this.currentIndex,
    cursor: cursor ?? this.cursor,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
  );

  @override
  List<Object?> get props => [
    loading,
    pages,
    queue,
    currentIndex,
    cursor,
    hasMore,
    isLoadingMore,
  ];
}

class VideoFeedBloc extends Bloc<VideoFeedEvent, VideoFeedState> {
  VideoFeedBloc({
    required this._scope,
    required this._currentUserId,
    this._initialVideoId,
    required this._videos,
    required this._studies,
  }) : super(const VideoFeedState()) {
    on<VideoFeedStarted>((_, emit) async {
      if (state.loading is Idle<void>) await _load(emit);
    });
    on<VideoFeedRefreshed>(
      (event, emit) => _load(emit).whenComplete(() => event.done?.complete()),
    );
    on<FeedPageChanged>(_onPageChanged);
    on<QueueVideoOpened>((event, emit) {
      final index = state.pages.indexWhere((v) => v.id == event.videoId);
      if (index >= 0) emit(state.copyWith(currentIndex: index));
    });
    on<VideoFeedbackWritten>((event, emit) {
      if (_scope is! PendingFeed) return;
      emit(
        state.copyWith(
          queue: [
            for (final v in state.queue)
              if (v.id != event.videoId) v,
          ],
        ),
      );
    });
    on<FeedVideoDeleted>(_onVideoDeleted);
  }

  /// 끝에서 N번째 페이지에 들어서면 다음 페이지를 미리 불러온다.
  static const _loadMoreThreshold = 3;

  final FeedScope _scope;
  final String _currentUserId;
  final String? _initialVideoId;
  final VideoRepository _videos;
  final StudyRepository _studies;

  Future<List<Video>> _fetch({DateTime? cursor}) async => switch (_scope) {
    PendingFeed() => _videos.fetchPendingFeedbackVideos([
      for (final study in await _studies.fetchMyStudies()) study.id,
    ], userId: _currentUserId),
    StudyFeed(:final studyId) => _videos.fetchFeedVideos([
      studyId,
    ], cursor: cursor),
  };

  Future<void> _load(Emitter<VideoFeedState> emit) async {
    final isFirstLoad = state.pages.isEmpty;
    // 맨 위에서 새로고침하면 새로 올라온 영상을 보여주고, 아니면 보던 영상을 유지한다
    final target = isFirstLoad
        ? _initialVideoId
        : state.currentIndex > 0
        ? state.pages.elementAtOrNull(state.currentIndex)?.id
        : null;
    if (state.loading is! Loaded<void>) {
      emit(state.copyWith(loading: const Loading()));
    }
    try {
      var videos = await _fetch();
      if (isFirstLoad && target != null && !videos.any((v) => v.id == target)) {
        // 알림으로 연 오래된 영상은 첫 페이지에 없을 수 있다
        videos = [await _videos.fetchVideo(target), ...videos];
      }
      emit(
        VideoFeedState(
          loading: const Loaded(null),
          pages: videos,
          queue: videos,
          currentIndex: max(0, videos.indexWhere((v) => v.id == target)),
          cursor: videos.lastOrNull?.createdAt,
          // 할 일 큐는 한 번에 모두 조회하므로 다음 페이지가 없다
          hasMore:
              _scope is StudyFeed &&
              videos.length >= AppConstants.defaultPageSize,
        ),
      );
    } catch (e) {
      emit(state.copyWith(loading: Failed(AppError.from(e))));
    }
  }

  Future<void> _onPageChanged(
    FeedPageChanged event,
    Emitter<VideoFeedState> emit,
  ) async {
    emit(state.copyWith(currentIndex: event.index));
    if (!state.hasMore ||
        state.isLoadingMore ||
        event.index < state.pages.length - _loadMoreThreshold) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true));
    try {
      final videos = await _fetch(cursor: state.cursor);
      final known = {for (final v in state.pages) v.id};
      final pages = [
        ...state.pages,
        for (final v in videos)
          if (!known.contains(v.id)) v,
      ];
      emit(
        state.copyWith(
          pages: pages,
          queue: pages,
          cursor: videos.lastOrNull?.createdAt,
          hasMore: videos.length >= AppConstants.defaultPageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      emit(state.copyWith(isLoadingMore: false));
    }
  }

  void _onVideoDeleted(FeedVideoDeleted event, Emitter<VideoFeedState> emit) {
    List<Video> without(List<Video> videos) => [
      for (final v in videos)
        if (v.id != event.videoId) v,
    ];
    final pages = without(state.pages);
    // 보던 자리를 유지한다 — 다음 영상, 없으면 이전 영상으로 옮겨 간다
    emit(
      state.copyWith(
        pages: pages,
        queue: without(state.queue),
        currentIndex: max(0, min(state.currentIndex, pages.length - 1)),
      ),
    );
  }
}
