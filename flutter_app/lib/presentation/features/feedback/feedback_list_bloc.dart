import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/feedback.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart' show ToastType;

enum FeedbackDirection { received, given }

sealed class FeedbackListEvent {
  const FeedbackListEvent();
}

final class FeedbackListStarted extends FeedbackListEvent {
  const FeedbackListStarted();
}

final class FeedbackListRefreshed extends FeedbackListEvent {
  const FeedbackListRefreshed([this.done]);
  final Completer<void>? done;
}

final class FeedbackListNextPageRequested extends FeedbackListEvent {
  const FeedbackListNextPageRequested();
}

final class ListedFeedbackEdited extends FeedbackListEvent {
  const ListedFeedbackEdited(this.feedback);
  final Feedback feedback;
}

final class ListedFeedbackDeleted extends FeedbackListEvent {
  const ListedFeedbackDeleted(this.feedbackId);
  final String feedbackId;
}

final class ListedAuthorBlocked extends FeedbackListEvent {
  const ListedAuthorBlocked({required this.userId, required this.name});
  final String userId;
  final String name;
}

class FeedbackListState extends Equatable {
  const FeedbackListState({
    this.feedbacks = const Idle(),
    this.cursor,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.message,
  });

  final LoadingState<List<Feedback>> feedbacks;

  /// 마지막으로 받은 항목의 시각. 항목을 지워도 유지해 페이지가 어긋나지 않게 한다.
  final DateTime? cursor;
  final bool hasMore;
  final bool isLoadingMore;
  final UserMessage? message;

  FeedbackListState copyWith({
    LoadingState<List<Feedback>>? feedbacks,
    DateTime? cursor,
    bool? hasMore,
    bool? isLoadingMore,
    UserMessage? message,
  }) => FeedbackListState(
    feedbacks: feedbacks ?? this.feedbacks,
    cursor: cursor ?? this.cursor,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [
    feedbacks,
    cursor,
    hasMore,
    isLoadingMore,
    message,
  ];
}

/// 받은/작성한 피드백 목록
class FeedbackListBloc extends Bloc<FeedbackListEvent, FeedbackListState> {
  FeedbackListBloc({
    required this._direction,
    required this._userId,
    required this._feedbacks,
    required this._blocks,
  }) : super(const FeedbackListState()) {
    on<FeedbackListStarted>((_, emit) async {
      if (state.feedbacks is! Loaded<List<Feedback>>) await _load(emit);
    });
    on<FeedbackListRefreshed>(
      (event, emit) => _load(emit).whenComplete(() => event.done?.complete()),
    );
    on<FeedbackListNextPageRequested>(_onNextPageRequested);
    on<ListedFeedbackEdited>(
      (event, emit) => emit(
        state.copyWith(
          feedbacks: _mapped(
            (all) => [
              for (final f in all)
                f.id == event.feedback.id ? event.feedback : f,
            ],
          ),
          message: UserMessage.success('피드백을 수정했습니다'),
        ),
      ),
    );
    on<ListedFeedbackDeleted>(_onDeleted);
    on<ListedAuthorBlocked>(_onAuthorBlocked);
  }

  final FeedbackDirection _direction;
  final String _userId;
  final FeedbackRepository _feedbacks;
  final BlockRepository _blocks;

  Future<List<Feedback>> _fetch({DateTime? cursor}) => switch (_direction) {
    FeedbackDirection.received => _feedbacks.fetchReceived(
      _userId,
      cursor: cursor,
    ),
    FeedbackDirection.given => _feedbacks.fetchGiven(_userId, cursor: cursor),
  };

  LoadingState<List<Feedback>> _mapped(
    List<Feedback> Function(List<Feedback>) change,
  ) => Loaded(change(state.feedbacks.valueOrNull ?? const []));

  Future<void> _load(Emitter<FeedbackListState> emit) async {
    if (state.feedbacks.valueOrNull == null) {
      emit(state.copyWith(feedbacks: const Loading()));
    }
    try {
      final page = await _fetch();
      emit(
        FeedbackListState(
          feedbacks: Loaded(page),
          cursor: page.lastOrNull?.createdAt,
          hasMore: page.length >= AppConstants.defaultPageSize,
        ),
      );
    } catch (e) {
      emit(state.copyWith(feedbacks: Failed(AppError.from(e))));
    }
  }

  Future<void> _onNextPageRequested(
    FeedbackListNextPageRequested event,
    Emitter<FeedbackListState> emit,
  ) async {
    if (!state.hasMore || state.isLoadingMore) return;
    emit(state.copyWith(isLoadingMore: true));
    try {
      final page = await _fetch(cursor: state.cursor);
      emit(
        state.copyWith(
          feedbacks: _mapped((all) => [...all, ...page]),
          cursor: page.lastOrNull?.createdAt,
          hasMore: page.length >= AppConstants.defaultPageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      emit(state.copyWith(isLoadingMore: false));
    }
  }

  Future<void> _onDeleted(
    ListedFeedbackDeleted event,
    Emitter<FeedbackListState> emit,
  ) async {
    try {
      await _feedbacks.deleteFeedback(event.feedbackId);
      emit(
        state.copyWith(
          feedbacks: _mapped(
            (all) => all.where((f) => f.id != event.feedbackId).toList(),
          ),
          message: UserMessage.success('피드백을 삭제했습니다'),
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }

  Future<void> _onAuthorBlocked(
    ListedAuthorBlocked event,
    Emitter<FeedbackListState> emit,
  ) async {
    try {
      await _blocks.blockUser(event.userId, name: event.name);
      emit(
        state.copyWith(
          feedbacks: _mapped(
            (all) => all.where((f) => f.authorId != event.userId).toList(),
          ),
          message: UserMessage.success('사용자를 차단했습니다'),
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          message: const UserMessage(
            '차단에 실패했습니다. 다시 시도해 주세요.',
            ToastType.error,
          ),
        ),
      );
    }
  }
}
