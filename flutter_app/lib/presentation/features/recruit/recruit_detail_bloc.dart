import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart' show ToastType;
import '../../services/analytics.dart';

sealed class RecruitDetailEvent {
  const RecruitDetailEvent();
}

final class RecruitDetailStarted extends RecruitDetailEvent {
  const RecruitDetailStarted();
}

final class RecruitDetailRefreshed extends RecruitDetailEvent {
  const RecruitDetailRefreshed([this.done]);
  final Completer<void>? done;
}

final class RecruitJoinRequested extends RecruitDetailEvent {
  const RecruitJoinRequested();
}

final class RecruitReplyTargetChanged extends RecruitDetailEvent {
  const RecruitReplyTargetChanged(this.comment);
  final RecruitComment? comment;
}

final class RecruitCommentSubmitted extends RecruitDetailEvent {
  const RecruitCommentSubmitted(this.content);
  final String content;
}

final class RecruitCommentDeleted extends RecruitDetailEvent {
  const RecruitCommentDeleted(this.commentId);
  final String commentId;
}

/// 수정 화면에서 저장했다.
final class RecruitPostEdited extends RecruitDetailEvent {
  const RecruitPostEdited(this.post);
  final RecruitPost post;
}

final class RecruitDetailStudyCreated extends RecruitDetailEvent {
  const RecruitDetailStudyCreated(this.studyId);
  final String studyId;
}

final class RecruitClosed extends RecruitDetailEvent {
  const RecruitClosed();
}

final class RecruitReopened extends RecruitDetailEvent {
  const RecruitReopened(this.deadline);
  final DateTime deadline;
}

final class RecruitDeletionConfirmed extends RecruitDetailEvent {
  const RecruitDeletionConfirmed();
}

final class RecruitUserBlocked extends RecruitDetailEvent {
  const RecruitUserBlocked({required this.userId, required this.name});
  final String userId;
  final String name;
}

class RecruitDetailState extends Equatable {
  const RecruitDetailState({
    required this.post,
    required this.currentUserId,
    this.comments = const Idle(),
    this.replyTarget,
    this.submission = const Idle(),
    this.lastCommentId,
    this.joinRequest = const Idle(),
    this.isProcessing = false,
    this.isDeleted = false,
    this.blockedUserId,
    this.message,
  });

  final RecruitPost post;
  final String currentUserId;
  final LoadingState<List<RecruitComment>> comments;
  final RecruitComment? replyTarget;
  final LoadingState<void> submission;

  /// 방금 등록해 스크롤해야 할 댓글
  final String? lastCommentId;
  final LoadingState<JoinRequest> joinRequest;
  final bool isProcessing;
  final bool isDeleted;
  final String? blockedUserId;
  final UserMessage? message;

  bool get isAuthor => post.authorId == currentUserId;

  /// 이미 멤버인지·신청했는지는 서버가 판정해 오류로 알려준다.
  bool get canRequestJoin =>
      !isAuthor && post.studyId != null && post.isRecruiting();

  int get interestedUserCount => switch (comments) {
    Loaded(:final value) => value.map((c) => c.authorId).toSet().difference({
      currentUserId,
    }).length,
    _ => post.commentCount,
  };

  RecruitDetailState copyWith({
    RecruitPost? post,
    LoadingState<List<RecruitComment>>? comments,
    RecruitComment? Function()? replyTarget,
    LoadingState<void>? submission,
    String? lastCommentId,
    LoadingState<JoinRequest>? joinRequest,
    bool? isProcessing,
    bool? isDeleted,
    String? blockedUserId,
    UserMessage? message,
  }) => RecruitDetailState(
    post: post ?? this.post,
    currentUserId: currentUserId,
    comments: comments ?? this.comments,
    replyTarget: replyTarget == null ? this.replyTarget : replyTarget(),
    submission: submission ?? this.submission,
    lastCommentId: lastCommentId ?? this.lastCommentId,
    joinRequest: joinRequest ?? this.joinRequest,
    isProcessing: isProcessing ?? this.isProcessing,
    isDeleted: isDeleted ?? this.isDeleted,
    blockedUserId: blockedUserId ?? this.blockedUserId,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [
    post,
    currentUserId,
    comments,
    replyTarget,
    submission,
    lastCommentId,
    joinRequest,
    isProcessing,
    isDeleted,
    blockedUserId,
    message,
  ];
}

class RecruitDetailBloc extends Bloc<RecruitDetailEvent, RecruitDetailState> {
  RecruitDetailBloc({
    required RecruitPost post,
    required String currentUserId,
    required this._recruit,
    required this._studies,
    required this._blocks,
    required this._analytics,
  }) : super(RecruitDetailState(post: post, currentUserId: currentUserId)) {
    on<RecruitDetailStarted>((_, emit) => _load(emit));
    on<RecruitDetailRefreshed>(
      (event, emit) => _load(emit).whenComplete(() => event.done?.complete()),
    );
    on<RecruitJoinRequested>(_onJoinRequested);
    on<RecruitReplyTargetChanged>(
      (event, emit) => emit(
        state.copyWith(
          replyTarget: () => event.comment,
          submission: const Idle(),
        ),
      ),
    );
    on<RecruitCommentSubmitted>(_onCommentSubmitted);
    on<RecruitCommentDeleted>(_onCommentDeleted);
    on<RecruitPostEdited>(
      (event, emit) => emit(state.copyWith(post: event.post)),
    );
    on<RecruitDetailStudyCreated>(_onStudyCreated);
    on<RecruitClosed>(
      (_, emit) => _changeStatus(
        emit,
        () => _recruit.closePost(state.post.id),
        '모집을 마감했습니다',
      ),
    );
    on<RecruitReopened>(
      (event, emit) => _changeStatus(
        emit,
        () => _recruit.reopenPost(state.post.id, event.deadline),
        '모집을 재개했습니다',
      ),
    );
    on<RecruitDeletionConfirmed>(_onDeletionConfirmed);
    on<RecruitUserBlocked>(_onUserBlocked);
  }

  final RecruitRepository _recruit;
  final StudyRepository _studies;
  final BlockRepository _blocks;
  final Analytics _analytics;

  Future<void> _load(Emitter<RecruitDetailState> emit) async {
    if (state.comments.valueOrNull == null) {
      emit(state.copyWith(comments: const Loading()));
    }
    await Future.wait([_loadComments(emit), _loadPost(emit)]);
  }

  Future<void> _loadComments(Emitter<RecruitDetailState> emit) async {
    try {
      final comments = await _recruit.fetchComments(state.post.id);
      emit(state.copyWith(comments: Loaded(comments)));
    } catch (e) {
      emit(state.copyWith(comments: Failed(AppError.from(e))));
    }
  }

  Future<void> _loadPost(Emitter<RecruitDetailState> emit) async {
    try {
      final post = await _recruit.fetchPost(state.post.id);
      emit(state.copyWith(post: post));
    } catch (_) {
      // 목록에서 받은 내용으로 계속 보여준다
    }
  }

  Future<void> _onJoinRequested(
    RecruitJoinRequested event,
    Emitter<RecruitDetailState> emit,
  ) async {
    if (!state.canRequestJoin || state.joinRequest is! Idle<JoinRequest>) {
      return;
    }
    emit(state.copyWith(joinRequest: const Loading()));
    try {
      final request = await _studies.requestJoinByPost(state.post.id);
      _analytics.track(AnalyticsEvents.studyJoinRequested, {
        'source': 'recruit_post',
      });
      emit(
        state.copyWith(
          joinRequest: Loaded(request),
          message: UserMessage.success('가입 신청을 보냈어요. 방장이 확인하면 알림으로 알려드릴게요.'),
        ),
      );
    } catch (e) {
      final error = AppError.from(e);
      emit(
        state.copyWith(
          // 연결이 끊긴 것뿐이면 다시 누를 수 있게 하고, 이미 멤버·신청함 등은 결과가 같으므로 남겨 둔다
          joinRequest: error is NetworkError ? const Idle() : Failed(error),
          message: UserMessage.error(error),
        ),
      );
    }
  }

  Future<void> _onCommentSubmitted(
    RecruitCommentSubmitted event,
    Emitter<RecruitDetailState> emit,
  ) async {
    if (state.submission.isLoading) return;
    emit(state.copyWith(submission: const Loading()));
    try {
      final comment = await _recruit.createComment(
        postId: state.post.id,
        parentId: state.replyTarget?.id,
        content: event.content,
      );
      emit(
        state.copyWith(
          submission: const Loaded(null),
          replyTarget: () => null,
          comments: Loaded([...?state.comments.valueOrNull, comment]),
          lastCommentId: comment.id,
          post: state.post.copyWith(commentCount: state.post.commentCount + 1),
        ),
      );
    } catch (e) {
      final error = AppError.from(e);
      emit(
        state.copyWith(
          submission: Failed(error),
          message: UserMessage.error(error),
        ),
      );
    }
  }

  Future<void> _onCommentDeleted(
    RecruitCommentDeleted event,
    Emitter<RecruitDetailState> emit,
  ) async {
    try {
      await _recruit.deleteComment(event.commentId);
      final all = state.comments.valueOrNull ?? const [];
      final remaining = [
        for (final c in all)
          if (c.id != event.commentId && c.parentId != event.commentId) c,
      ];
      final count = state.post.commentCount - (all.length - remaining.length);
      emit(
        state.copyWith(
          comments: Loaded(remaining),
          replyTarget: remaining.contains(state.replyTarget)
              ? null
              : () => null,
          post: state.post.copyWith(commentCount: count < 0 ? 0 : count),
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }

  Future<void> _onStudyCreated(
    RecruitDetailStudyCreated event,
    Emitter<RecruitDetailState> emit,
  ) async {
    try {
      final post = await _recruit.linkStudy(
        postId: state.post.id,
        studyId: event.studyId,
      );
      emit(
        state.copyWith(
          post: post,
          message: UserMessage.success('모집 글과 스터디방이 연결되었습니다'),
        ),
      );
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

  Future<void> _changeStatus(
    Emitter<RecruitDetailState> emit,
    Future<RecruitPost> Function() action,
    String successMessage,
  ) async {
    emit(state.copyWith(isProcessing: true));
    try {
      final post = await action();
      emit(
        state.copyWith(
          isProcessing: false,
          post: post,
          message: UserMessage.success(successMessage),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isProcessing: false,
          message: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }

  Future<void> _onDeletionConfirmed(
    RecruitDeletionConfirmed event,
    Emitter<RecruitDetailState> emit,
  ) async {
    emit(state.copyWith(isProcessing: true));
    try {
      await _recruit.deletePost(state.post.id);
      emit(state.copyWith(isProcessing: false, isDeleted: true));
    } catch (e) {
      emit(
        state.copyWith(
          isProcessing: false,
          message: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }

  Future<void> _onUserBlocked(
    RecruitUserBlocked event,
    Emitter<RecruitDetailState> emit,
  ) async {
    try {
      await _blocks.blockUser(event.userId, name: event.name);
      emit(
        state.copyWith(
          blockedUserId: event.userId,
          comments: switch (state.comments) {
            Loaded(:final value) => Loaded([
              for (final c in value)
                if (c.authorId != event.userId) c,
            ]),
            final other => other,
          },
          // 글쓴이를 차단하면 화면이 닫히고 목록이 안내를 띄운다
          message: event.userId == state.post.authorId
              ? null
              : UserMessage.success('사용자를 차단했습니다'),
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }
}
