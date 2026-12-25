import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';

// MARK: - Hub

sealed class QuickFeedbackEvent {
  const QuickFeedbackEvent();
}

final class QuickFeedbackStarted extends QuickFeedbackEvent {
  const QuickFeedbackStarted();
}

final class QuickFeedbackRefreshed extends QuickFeedbackEvent {
  const QuickFeedbackRefreshed([this.done]);
  final Completer<void>? done;
}

/// 대기 중인 요청의 피드백을 맡는다. 성공하면 [QuickFeedbackState.claimed]로 작성 화면을 연다.
final class QuickFeedbackClaimed extends QuickFeedbackEvent {
  const QuickFeedbackClaimed(this.requestId);
  final String requestId;
}

final class QuickFeedbackRequestClosed extends QuickFeedbackEvent {
  const QuickFeedbackRequestClosed(this.requestId);
  final String requestId;
}

class QuickFeedbackState extends Equatable {
  const QuickFeedbackState({
    this.dashboard = const Idle(),
    this.isClaiming = false,
    this.claimed,
    this.error,
  });

  final LoadingState<QuickFeedbackDashboard> dashboard;
  final bool isClaiming;
  final ClaimedQuickFeedback? claimed;

  /// 대화 상자로 알릴 오류
  final UserMessage? error;

  QuickFeedbackState copyWith({
    LoadingState<QuickFeedbackDashboard>? dashboard,
    bool? isClaiming,
    ClaimedQuickFeedback? claimed,
    UserMessage? error,
  }) => QuickFeedbackState(
    dashboard: dashboard ?? this.dashboard,
    isClaiming: isClaiming ?? this.isClaiming,
    claimed: claimed ?? this.claimed,
    error: error ?? this.error,
  );

  @override
  List<Object?> get props => [dashboard, isClaiming, claimed, error];
}

class QuickFeedbackBloc extends Bloc<QuickFeedbackEvent, QuickFeedbackState> {
  QuickFeedbackBloc(this._quickFeedback) : super(const QuickFeedbackState()) {
    on<QuickFeedbackStarted>((_, emit) => _load(emit));
    on<QuickFeedbackRefreshed>(
      (event, emit) => _load(emit).whenComplete(() => event.done?.complete()),
    );
    on<QuickFeedbackClaimed>(_onClaimed);
    on<QuickFeedbackRequestClosed>(_onRequestClosed);
  }

  final QuickFeedbackRepository _quickFeedback;

  Future<void> _load(Emitter<QuickFeedbackState> emit) async {
    if (state.dashboard.valueOrNull == null) {
      emit(state.copyWith(dashboard: const Loading()));
    }
    try {
      final dashboard = await _quickFeedback.fetchDashboard();
      emit(state.copyWith(dashboard: Loaded(dashboard)));
    } catch (e) {
      emit(state.copyWith(dashboard: Failed(AppError.from(e))));
    }
  }

  Future<void> _onClaimed(
    QuickFeedbackClaimed event,
    Emitter<QuickFeedbackState> emit,
  ) async {
    if (state.isClaiming) return;
    emit(state.copyWith(isClaiming: true));
    try {
      final claimed = await _quickFeedback.claim(event.requestId);
      emit(state.copyWith(isClaiming: false, claimed: claimed));
    } catch (e) {
      emit(
        state.copyWith(
          isClaiming: false,
          error: UserMessage.error(AppError.from(e)),
        ),
      );
      // 다른 사람이 먼저 맡았을 수 있어 목록을 맞춘다
      await _load(emit);
    }
  }

  Future<void> _onRequestClosed(
    QuickFeedbackRequestClosed event,
    Emitter<QuickFeedbackState> emit,
  ) async {
    try {
      await _quickFeedback.closeRequest(event.requestId);
      await _load(emit);
    } catch (e) {
      emit(state.copyWith(error: UserMessage.error(AppError.from(e))));
    }
  }
}

// MARK: - Request detail

class QuickFeedbackDetailState extends Equatable {
  const QuickFeedbackDetailState({required this.reviews, this.message});

  final List<QuickFeedbackReview> reviews;
  final UserMessage? message;

  @override
  List<Object?> get props => [reviews, message];
}

/// 받은 빠른 피드백에서 신고·차단한 항목을 화면에서 뺀다.
class QuickFeedbackDetailCubit extends Cubit<QuickFeedbackDetailState> {
  QuickFeedbackDetailCubit(List<QuickFeedbackReview> reviews, this._blocks)
    : super(QuickFeedbackDetailState(reviews: reviews));

  final BlockRepository _blocks;

  void removeReported(String reviewId) => _keep((r) => r.id != reviewId);

  Future<void> blockReviewer(QuickFeedbackReview review) async {
    try {
      await _blocks.blockUser(review.reviewerId, name: review.reviewerName);
      if (isClosed) return;
      _keep(
        (r) => r.reviewerId != review.reviewerId,
        message: UserMessage.success('사용자를 차단했습니다'),
      );
    } catch (e) {
      if (isClosed) return;
      emit(
        QuickFeedbackDetailState(
          reviews: state.reviews,
          message: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }

  void _keep(bool Function(QuickFeedbackReview) test, {UserMessage? message}) =>
      emit(
        QuickFeedbackDetailState(
          reviews: state.reviews.where(test).toList(),
          message: message,
        ),
      );
}

// MARK: - Review write

class QuickReviewState extends Equatable {
  const QuickReviewState({
    required this.focusArea,
    this.positive = '',
    this.improvement = '',
    this.isSubmitting = false,
    this.error,
    this.closingMessage,
  });

  static const minimumLength = 20;

  final QuickFeedbackFocusArea focusArea;
  final String positive;
  final String improvement;
  final bool isSubmitting;
  final UserMessage? error;

  /// 값이 생기면 화면을 닫고 허브에서 보여준다.
  final UserMessage? closingMessage;

  bool get isValid =>
      positive.trim().length >= minimumLength &&
      improvement.trim().length >= minimumLength;

  QuickReviewState copyWith({
    QuickFeedbackFocusArea? focusArea,
    String? positive,
    String? improvement,
    bool? isSubmitting,
    UserMessage? error,
    UserMessage? closingMessage,
  }) => QuickReviewState(
    focusArea: focusArea ?? this.focusArea,
    positive: positive ?? this.positive,
    improvement: improvement ?? this.improvement,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    error: error ?? this.error,
    closingMessage: closingMessage ?? this.closingMessage,
  );

  @override
  List<Object?> get props => [
    focusArea,
    positive,
    improvement,
    isSubmitting,
    error,
    closingMessage,
  ];
}

class QuickReviewCubit extends Cubit<QuickReviewState> {
  QuickReviewCubit({
    required this._claimed,
    required this._quickFeedback,
    required this._blocks,
  }) : super(QuickReviewState(focusArea: _claimed.request.focusArea));

  final ClaimedQuickFeedback _claimed;
  final QuickFeedbackRepository _quickFeedback;
  final BlockRepository _blocks;

  void change({
    QuickFeedbackFocusArea? focusArea,
    String? positive,
    String? improvement,
  }) => emit(
    state.copyWith(
      focusArea: focusArea,
      positive: positive,
      improvement: improvement,
    ),
  );

  Future<void> submit() async {
    if (!state.isValid || state.isSubmitting) return;
    await _run(() async {
      await _quickFeedback.submitReview(
        assignmentId: _claimed.assignmentId,
        positiveText: state.positive.trim(),
        improvementText: state.improvement.trim(),
        focusArea: state.focusArea,
      );
      return UserMessage.success('피드백을 보냈습니다');
    });
  }

  /// 신고한 영상은 더 맡지 않도록 배정을 취소하고 나간다.
  Future<void> leaveAfterReport({required bool alreadyReported}) => _run(
    () async {
      await _cancelAssignment();
      return UserMessage.info(alreadyReported ? '이미 신고한 영상입니다' : '영상을 신고했습니다');
    },
  );

  Future<void> blockUploader() => _run(() async {
    final request = _claimed.request;
    await _blocks.blockUser(request.uploaderId, name: request.uploaderName);
    await _cancelAssignment();
    return UserMessage.success('사용자를 차단했습니다');
  });

  Future<void> _cancelAssignment() async {
    try {
      await _quickFeedback.cancelAssignment(_claimed.assignmentId);
    } catch (_) {
      // 취소하지 못해도 배정은 서버에서 30분 뒤 만료된다
    }
  }

  Future<void> _run(Future<UserMessage> Function() action) async {
    emit(state.copyWith(isSubmitting: true));
    try {
      final message = await action();
      if (isClosed) return;
      emit(state.copyWith(isSubmitting: false, closingMessage: message));
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          isSubmitting: false,
          error: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }
}

extension QuickFeedbackRequestText on QuickFeedbackRequest {
  String get statusText => switch (status) {
    QuickFeedbackRequestStatus.open => '피드백을 기다리고 있어요',
    QuickFeedbackRequestStatus.completed => '목표 피드백을 모두 받았어요',
    QuickFeedbackRequestStatus.expired => '요청이 만료되었어요',
    QuickFeedbackRequestStatus.closed => '요청을 종료했어요',
  };

  String? get note => feedbackRequest?.nonBlankOrNull;
}
