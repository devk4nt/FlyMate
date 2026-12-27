import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/entities/video.dart';
import '../../../domain/repositories/repositories.dart';

sealed class StudyDetailEvent {
  const StudyDetailEvent();
}

final class StudyDetailStarted extends StudyDetailEvent {
  const StudyDetailStarted();
}

final class StudyDetailRefreshed extends StudyDetailEvent {
  const StudyDetailRefreshed([this.done]);
  final Completer<void>? done;
}

final class MoreVideosRequested extends StudyDetailEvent {
  const MoreVideosRequested();
}

/// 편집 시트를 새로 연다. 이전 저장 실패 메시지를 지운다.
final class StudyEditorOpened extends StudyDetailEvent {
  const StudyEditorOpened();
}

/// 공지 저장. null이면 공지를 내린다.
final class NoticeSaved extends StudyDetailEvent {
  const NoticeSaved(this.notice);
  final String? notice;
}

final class DeadlinesSaved extends StudyDetailEvent {
  const DeadlinesSaved({
    required this.videoWeekday,
    required this.feedbackWeekday,
  });
  final int? videoWeekday;
  final int? feedbackWeekday;
}

class StudyDetailState extends Equatable {
  const StudyDetailState({
    required this.study,
    this.videos = const Idle(),
    this.page = const PaginatedState(),
    this.pendingRequestCount = 0,
    this.saving = const Idle(),
  });

  final Study study;
  final LoadingState<void> videos;
  final PaginatedState<Video> page;
  final int pendingRequestCount;

  /// 공지·마감 요일 편집 시트의 저장 상태. [Loaded]가 되면 시트를 닫는다.
  final LoadingState<void> saving;

  StudyDetailState copyWith({
    Study? study,
    LoadingState<void>? videos,
    PaginatedState<Video>? page,
    int? pendingRequestCount,
    LoadingState<void>? saving,
  }) => StudyDetailState(
    study: study ?? this.study,
    videos: videos ?? this.videos,
    page: page ?? this.page,
    pendingRequestCount: pendingRequestCount ?? this.pendingRequestCount,
    saving: saving ?? this.saving,
  );

  @override
  List<Object?> get props => [study, videos, page, pendingRequestCount, saving];
}

class StudyDetailBloc extends Bloc<StudyDetailEvent, StudyDetailState> {
  StudyDetailBloc({
    required Study study,
    required this._currentUserId,
    required this._studies,
    required this._videos,
    this._now = DateTime.now,
  }) : super(StudyDetailState(study: study)) {
    on<StudyDetailStarted>((_, emit) async {
      emit(state.copyWith(videos: const Loading()));
      await Future.wait([_loadVideos(emit), _loadPendingCount(emit)]);
    });
    on<StudyDetailRefreshed>((event, emit) async {
      if (state.videos is! Loaded<void>) {
        emit(state.copyWith(videos: const Loading()));
      }
      await Future.wait([
        _loadStudy(emit),
        _loadVideos(emit),
        _loadPendingCount(emit),
      ]);
      event.done?.complete();
    });
    on<MoreVideosRequested>(_onMoreRequested);
    on<StudyEditorOpened>(
      (_, emit) => emit(state.copyWith(saving: const Idle())),
    );
    on<NoticeSaved>(_onNoticeSaved);
    on<DeadlinesSaved>(_onDeadlinesSaved);
  }

  final String _currentUserId;
  final StudyRepository _studies;
  final VideoRepository _videos;
  final DateTime Function() _now;

  bool get isOwner => state.study.ownerId == _currentUserId;

  /// 멤버 승인·위임·내보내기 결과를 반영한다. 실패해도 기존 정보로 화면을 유지한다.
  Future<void> _loadStudy(Emitter<StudyDetailState> emit) async {
    try {
      final study = await _studies.fetchStudy(state.study.id);
      emit(state.copyWith(study: study));
    } catch (_) {}
  }

  Future<void> _loadVideos(Emitter<StudyDetailState> emit) async {
    try {
      final videos = await _videos.fetchVideos(state.study.id);
      emit(
        state.copyWith(
          videos: const Loaded(null),
          page: PaginatedState.first(videos, (v) => v.createdAt),
        ),
      );
    } catch (e) {
      emit(state.copyWith(videos: Failed(AppError.from(e))));
    }
  }

  Future<void> _loadPendingCount(Emitter<StudyDetailState> emit) async {
    if (!isOwner) return;
    try {
      final requests = await _studies.fetchPendingRequests(state.study.id);
      emit(state.copyWith(pendingRequestCount: requests.length));
    } catch (_) {}
  }

  Future<void> _onMoreRequested(
    MoreVideosRequested event,
    Emitter<StudyDetailState> emit,
  ) async {
    if (!state.page.canLoadMore) return;
    emit(state.copyWith(page: state.page.copyWith(isLoadingMore: true)));
    try {
      final videos = await _videos.fetchVideos(
        state.study.id,
        cursor: state.page.cursor,
      );
      emit(
        state.copyWith(page: state.page.appending(videos, (v) => v.createdAt)),
      );
    } catch (_) {
      emit(state.copyWith(page: state.page.copyWith(isLoadingMore: false)));
    }
  }

  Future<void> _onNoticeSaved(
    NoticeSaved event,
    Emitter<StudyDetailState> emit,
  ) async {
    final notice = event.notice?.nonBlankOrNull;
    // 빈 문자열 저장은 무시한다 — 삭제는 null로만 요청한다
    if (event.notice != null && notice == null) return;
    emit(state.copyWith(saving: const Loading()));
    try {
      await _studies.updateNotice(state.study.id, notice);
      emit(
        state.copyWith(
          saving: const Loaded(null),
          study: state.study.copyWith(
            notice: () => notice,
            noticeUpdatedAt: () => notice == null ? null : _now(),
          ),
        ),
      );
    } catch (e) {
      emit(state.copyWith(saving: Failed(AppError.from(e))));
    }
  }

  Future<void> _onDeadlinesSaved(
    DeadlinesSaved event,
    Emitter<StudyDetailState> emit,
  ) async {
    emit(state.copyWith(saving: const Loading()));
    try {
      await _studies.updateDeadlines(
        state.study.id,
        videoWeekday: event.videoWeekday,
        feedbackWeekday: event.feedbackWeekday,
      );
      emit(
        state.copyWith(
          saving: const Loaded(null),
          study: state.study.copyWith(
            videoDeadlineWeekday: () => event.videoWeekday,
            feedbackDeadlineWeekday: () => event.feedbackWeekday,
          ),
        ),
      );
    } catch (e) {
      emit(state.copyWith(saving: Failed(AppError.from(e))));
    }
  }
}
