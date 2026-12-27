import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart' show ToastType;

sealed class RecruitListEvent {
  const RecruitListEvent();
}

final class RecruitListStarted extends RecruitListEvent {
  const RecruitListStarted();
}

final class RecruitListRefreshed extends RecruitListEvent {
  const RecruitListRefreshed([this.done]);
  final Completer<void>? done;
}

final class RecruitListNextPageRequested extends RecruitListEvent {
  const RecruitListNextPageRequested();
}

final class RecruitFilterChanged extends RecruitListEvent {
  const RecruitFilterChanged(this.filter);
  final RecruitPostFilter filter;
}

final class RecruitPostCreated extends RecruitListEvent {
  const RecruitPostCreated(this.post);
  final RecruitPost post;
}

/// 새 글로 만든 스터디방을 글에 연결한다.
final class RecruitStudyCreated extends RecruitListEvent {
  const RecruitStudyCreated({required this.postId, required this.studyId});
  final String postId;
  final String studyId;
}

/// 상세 화면에서 바뀐 글을 목록에 반영한다.
final class RecruitPostUpdated extends RecruitListEvent {
  const RecruitPostUpdated(this.post);
  final RecruitPost post;
}

final class RecruitPostDeleted extends RecruitListEvent {
  const RecruitPostDeleted(this.postId);
  final String postId;
}

final class RecruitAuthorBlocked extends RecruitListEvent {
  const RecruitAuthorBlocked(this.userId);
  final String userId;
}

class RecruitListState extends Equatable {
  const RecruitListState({
    this.posts = const Idle(),
    this.filter = const RecruitPostFilter(),
    this.cursor,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.message,
  });

  final LoadingState<List<RecruitPost>> posts;
  final RecruitPostFilter filter;
  final DateTime? cursor;
  final bool hasMore;
  final bool isLoadingMore;
  final UserMessage? message;

  RecruitListState copyWith({
    LoadingState<List<RecruitPost>>? posts,
    RecruitPostFilter? filter,
    DateTime? cursor,
    bool? hasMore,
    bool? isLoadingMore,
    UserMessage? message,
  }) => RecruitListState(
    posts: posts ?? this.posts,
    filter: filter ?? this.filter,
    cursor: cursor ?? this.cursor,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [
    posts,
    filter,
    cursor,
    hasMore,
    isLoadingMore,
    message,
  ];
}

class RecruitListBloc extends Bloc<RecruitListEvent, RecruitListState> {
  RecruitListBloc(this._recruit) : super(const RecruitListState()) {
    on<RecruitListStarted>((_, emit) async {
      if (state.posts is Idle<List<RecruitPost>>) await _load(emit);
    });
    on<RecruitListRefreshed>(
      (event, emit) => _load(emit).whenComplete(() => event.done?.complete()),
    );
    on<RecruitListNextPageRequested>(_onNextPageRequested);
    on<RecruitFilterChanged>((event, emit) {
      emit(state.copyWith(filter: event.filter));
      return _load(emit);
    });
    on<RecruitPostCreated>(
      (event, emit) =>
          emit(state.copyWith(posts: _mapped((all) => [event.post, ...all]))),
    );
    on<RecruitStudyCreated>(_onStudyCreated);
    on<RecruitPostUpdated>((event, emit) => _emitUpdated(emit, event.post));
    on<RecruitPostDeleted>(
      (event, emit) => emit(
        state.copyWith(
          posts: _mapped(
            (all) => all.where((p) => p.id != event.postId).toList(),
          ),
          message: UserMessage.success('모집 글이 삭제되었습니다'),
        ),
      ),
    );
    on<RecruitAuthorBlocked>(
      (event, emit) => emit(
        state.copyWith(
          posts: _mapped(
            (all) => all.where((p) => p.authorId != event.userId).toList(),
          ),
          message: UserMessage.success('사용자를 차단했습니다'),
        ),
      ),
    );
  }

  final RecruitRepository _recruit;

  LoadingState<List<RecruitPost>> _mapped(
    List<RecruitPost> Function(List<RecruitPost>) change,
  ) => Loaded(change(state.posts.valueOrNull ?? const []));

  void _emitUpdated(Emitter<RecruitListState> emit, RecruitPost post) => emit(
    state.copyWith(
      posts: _mapped(
        (all) => [for (final p in all) p.id == post.id ? post : p],
      ),
    ),
  );

  Future<void> _load(Emitter<RecruitListState> emit) async {
    if (state.posts.valueOrNull == null) {
      emit(state.copyWith(posts: const Loading()));
    }
    final filter = state.filter;
    try {
      final posts = await _recruit.fetchPosts(filter);
      // 기다리는 사이 필터가 바뀌었으면 늦게 온 결과를 버린다
      if (filter != state.filter) return;
      emit(
        RecruitListState(
          posts: Loaded(posts),
          filter: filter,
          cursor: posts.lastOrNull?.createdAt,
          hasMore: posts.length >= AppConstants.defaultPageSize,
        ),
      );
    } catch (e) {
      if (filter != state.filter) return;
      emit(state.copyWith(posts: Failed(AppError.from(e))));
    }
  }

  Future<void> _onNextPageRequested(
    RecruitListNextPageRequested event,
    Emitter<RecruitListState> emit,
  ) async {
    if (!state.hasMore || state.isLoadingMore) return;
    final filter = state.filter;
    emit(state.copyWith(isLoadingMore: true));
    try {
      final posts = await _recruit.fetchPosts(filter, cursor: state.cursor);
      if (filter != state.filter) return;
      emit(
        state.copyWith(
          posts: _mapped((all) => [...all, ...posts]),
          cursor: posts.lastOrNull?.createdAt,
          hasMore: posts.length >= AppConstants.defaultPageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      emit(state.copyWith(isLoadingMore: false));
    }
  }

  Future<void> _onStudyCreated(
    RecruitStudyCreated event,
    Emitter<RecruitListState> emit,
  ) async {
    try {
      final post = await _recruit.linkStudy(
        postId: event.postId,
        studyId: event.studyId,
      );
      _emitUpdated(emit, post);
      emit(state.copyWith(message: UserMessage.success('모집 글과 스터디방이 준비되었습니다')));
    } catch (_) {
      emit(
        state.copyWith(
          message: const UserMessage(
            '스터디방은 만들어졌지만 모집 글 연결에 실패했습니다',
            ToastType.error,
          ),
        ),
      );
    }
  }
}
