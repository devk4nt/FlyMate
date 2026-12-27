import 'dart:async';

import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/feedback.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/entities/video.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/mention_utils.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart' show ToastType;
import '../../services/analytics.dart';

sealed class VideoDetailEvent {
  const VideoDetailEvent();
}

final class VideoDetailStarted extends VideoDetailEvent {
  const VideoDetailStarted();
}

/// 피드백 시트를 열었다 — 멘션 후보를 처음 한 번만 받는다.
final class FeedbackSheetOpened extends VideoDetailEvent {
  const FeedbackSheetOpened();
}

/// 입력창 전송. 답글 대상이 있으면 답글로, 없으면 [timestamp]의 피드백으로 등록한다.
final class ComposerSubmitted extends VideoDetailEvent {
  const ComposerSubmitted(this.content, {required this.timestamp});
  final String content;
  final Duration timestamp;
}

final class ReplyTargetChanged extends VideoDetailEvent {
  const ReplyTargetChanged(this.feedback);
  final Feedback? feedback;
}

/// 피드백 시점으로 재생 위치를 옮긴다.
final class FeedbackSeeked extends VideoDetailEvent {
  const FeedbackSeeked(this.feedback);
  final Feedback feedback;
}

/// 플레이어에서 고른 피드백을 목록에서 강조한다.
final class FeedbackFocused extends VideoDetailEvent {
  const FeedbackFocused(this.feedback);
  final Feedback feedback;
}

final class RepliesToggled extends VideoDetailEvent {
  const RepliesToggled(this.feedbackId);
  final String feedbackId;
}

final class ReplyDeleted extends VideoDetailEvent {
  const ReplyDeleted(this.comment);
  final FeedbackComment comment;
}

final class AcknowledgementToggled extends VideoDetailEvent {
  const AcknowledgementToggled(this.feedback);
  final Feedback feedback;
}

/// 수정 시트에서 저장된 결과를 목록에 반영한다.
final class FeedbackEdited extends VideoDetailEvent {
  const FeedbackEdited(this.feedback);
  final Feedback feedback;
}

final class FeedbackDeleted extends VideoDetailEvent {
  const FeedbackDeleted(this.feedbackId);
  final String feedbackId;
}

final class FeedbackAuthorBlocked extends VideoDetailEvent {
  const FeedbackAuthorBlocked({required this.userId, required this.name});
  final String userId;
  final String name;
}

final class VideoDeleteConfirmed extends VideoDetailEvent {
  const VideoDeleteConfirmed();
}

/// 플레이어가 재생해야 할 피드백 장면. 같은 피드백을 다시 탭해도 동작하도록 인스턴스로 비교한다.
class SeekRequest {
  const SeekRequest(this.feedback);
  final Feedback feedback;
}

class VideoDetailState extends Equatable {
  const VideoDetailState({
    required this.video,
    this.feedbacks = const Idle(),
    this.members = const [],
    this.focusedFeedbackId,
    this.seekRequest,
    this.expandedIds = const {},
    this.replies = const {},
    this.replyTarget,
    this.submission = const Idle(),
    this.lastCreated,
    this.isVideoDeleted = false,
    this.message,
  });

  final Video video;
  final LoadingState<List<Feedback>> feedbacks;
  final List<StudyMember> members;

  /// 잠시 강조하고 스크롤할 피드백
  final String? focusedFeedbackId;
  final SeekRequest? seekRequest;
  final Set<String> expandedIds;
  final Map<String, LoadingState<List<FeedbackComment>>> replies;
  final Feedback? replyTarget;

  /// 입력창 전송 상태. [Loaded]가 되면 입력창을 비운다.
  final LoadingState<void> submission;

  /// 방금 등록한 내 피드백 — 피드가 할 일 큐에서 이 영상을 뺄 때 쓴다.
  final Feedback? lastCreated;
  final bool isVideoDeleted;
  final UserMessage? message;

  int get feedbackCount => feedbacks.valueOrNull?.length ?? video.feedbackCount;

  /// 영상 주인이 다른 사람에게 받은 피드백
  List<Feedback> get received => [
    for (final f in feedbacks.valueOrNull ?? const <Feedback>[])
      if (f.authorId != video.uploaderId) f,
  ];

  /// 받은 피드백 중 아직 확인 표시를 하지 않은 개수
  int get pendingCount => received.where((f) => !f.isAcknowledged).length;

  bool hasFeedbackFrom(String userId) =>
      feedbacks.valueOrNull?.any((f) => f.authorId == userId) ?? false;

  VideoDetailState copyWith({
    LoadingState<List<Feedback>>? feedbacks,
    List<StudyMember>? members,
    String? Function()? focusedFeedbackId,
    SeekRequest? seekRequest,
    Set<String>? expandedIds,
    Map<String, LoadingState<List<FeedbackComment>>>? replies,
    Feedback? Function()? replyTarget,
    LoadingState<void>? submission,
    Feedback? lastCreated,
    bool? isVideoDeleted,
    UserMessage? message,
  }) => VideoDetailState(
    video: video,
    feedbacks: feedbacks ?? this.feedbacks,
    members: members ?? this.members,
    focusedFeedbackId: focusedFeedbackId == null
        ? this.focusedFeedbackId
        : focusedFeedbackId(),
    seekRequest: seekRequest ?? this.seekRequest,
    expandedIds: expandedIds ?? this.expandedIds,
    replies: replies ?? this.replies,
    replyTarget: replyTarget == null ? this.replyTarget : replyTarget(),
    submission: submission ?? this.submission,
    lastCreated: lastCreated ?? this.lastCreated,
    isVideoDeleted: isVideoDeleted ?? this.isVideoDeleted,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [
    video,
    feedbacks,
    members,
    focusedFeedbackId,
    seekRequest,
    expandedIds,
    replies,
    replyTarget,
    submission,
    lastCreated,
    isVideoDeleted,
    message,
  ];
}

class VideoDetailBloc extends Bloc<VideoDetailEvent, VideoDetailState> {
  VideoDetailBloc({
    required Video video,
    String? focusedFeedbackId,
    required this._currentUserId,
    required this._feedbacks,
    required this._comments,
    required this._studies,
    required this._videos,
    required this._blocks,
    required this._analytics,
    this._now = DateTime.now,
  }) : super(
         VideoDetailState(video: video, focusedFeedbackId: focusedFeedbackId),
       ) {
    on<VideoDetailStarted>(_onStarted);
    on<FeedbackSheetOpened>(_onSheetOpened);
    on<ComposerSubmitted>(_onComposerSubmitted);
    on<ReplyTargetChanged>(
      (event, emit) => emit(
        state.copyWith(
          replyTarget: () => event.feedback,
          submission: const Idle(),
        ),
      ),
    );
    on<FeedbackSeeked>(
      (event, emit) =>
          emit(state.copyWith(seekRequest: SeekRequest(event.feedback))),
    );
    on<FeedbackFocused>((event, emit) async {
      emit(state.copyWith(focusedFeedbackId: () => event.feedback.id));
      await _clearHighlight(emit);
    });
    on<RepliesToggled>(_onRepliesToggled);
    on<ReplyDeleted>(_onReplyDeleted);
    on<AcknowledgementToggled>(_onAcknowledgementToggled);
    on<FeedbackEdited>(
      (event, emit) => emit(
        state.copyWith(
          feedbacks: _updating(event.feedback.id, (_) => event.feedback),
          message: UserMessage.success('댓글이 수정되었습니다'),
        ),
      ),
    );
    on<FeedbackDeleted>(_onFeedbackDeleted);
    on<FeedbackAuthorBlocked>(_onAuthorBlocked);
    on<VideoDeleteConfirmed>(_onVideoDeleteConfirmed);
  }

  static const _highlightDuration = Duration(seconds: 2);

  final String _currentUserId;
  final FeedbackRepository _feedbacks;
  final FeedbackCommentRepository _comments;
  final StudyRepository _studies;
  final VideoRepository _videos;
  final BlockRepository _blocks;
  final Analytics _analytics;
  final DateTime Function() _now;

  /// 연속 탭으로 요청이 엇갈리지 않도록 처리 중인 확인 표시를 기억한다.
  final _acknowledging = <String>{};

  /// 실시간 구독은 한 번만 연다 (조회 재시도 때 중복 구독 방지)
  var _isObserving = false;

  bool get isUploader => state.video.uploaderId == _currentUserId;

  Future<void> _onStarted(
    VideoDetailStarted event,
    Emitter<VideoDetailState> emit,
  ) async {
    if (state.feedbacks is! Loaded<List<Feedback>>) {
      emit(state.copyWith(feedbacks: const Loading()));
    }
    await Future.wait([
      _loadFeedbacks(emit),
      if (!_isObserving) _observe(emit),
    ]);
  }

  Future<void> _observe(Emitter<VideoDetailState> emit) {
    _isObserving = true;
    return emit.onEach(
      _feedbacks.observeFeedbacks(state.video.id),
      onData: (feedbacks) => emit(state.copyWith(feedbacks: Loaded(feedbacks))),
      onError: (_, _) {}, // 실시간이 끊겨도 조회한 목록은 그대로 쓴다
    );
  }

  Future<void> _loadFeedbacks(Emitter<VideoDetailState> emit) async {
    try {
      final feedbacks = await _feedbacks.fetchFeedbacks(state.video.id);
      emit(state.copyWith(feedbacks: Loaded(feedbacks)));
      final focused = feedbacks
          .where((f) => f.id == state.focusedFeedbackId)
          .firstOrNull;
      if (focused == null) return;
      emit(state.copyWith(seekRequest: SeekRequest(focused)));
      await _clearHighlight(emit);
    } catch (e) {
      emit(state.copyWith(feedbacks: Failed(AppError.from(e))));
    }
  }

  Future<void> _clearHighlight(Emitter<VideoDetailState> emit) async {
    final id = state.focusedFeedbackId;
    await Future<void>.delayed(_highlightDuration);
    // 그 사이 다른 피드백으로 포커스가 옮겨 갔으면 건드리지 않는다
    if (!emit.isDone && state.focusedFeedbackId == id) {
      emit(state.copyWith(focusedFeedbackId: () => null));
    }
  }

  Future<void> _onSheetOpened(
    FeedbackSheetOpened event,
    Emitter<VideoDetailState> emit,
  ) async {
    if (state.members.isNotEmpty) return;
    try {
      final study = await _studies.fetchStudy(state.video.studyId);
      emit(state.copyWith(members: study.members));
    } catch (_) {
      // 멘션 후보가 없어도 피드백은 작성할 수 있다
    }
  }

  Future<void> _onComposerSubmitted(
    ComposerSubmitted event,
    Emitter<VideoDetailState> emit,
  ) async {
    if (state.submission.isLoading) return;
    emit(state.copyWith(submission: const Loading()));
    final mentions = MentionUtils.mentionedUserIds(
      event.content,
      state.members,
    ).toList();
    try {
      if (state.replyTarget case final target?) {
        final comment = await _comments.createComment(
          feedbackId: target.id,
          content: event.content,
          mentionedUserIds: mentions,
        );
        _emitReplyCreated(emit, comment);
      } else {
        final feedback = await _feedbacks.createFeedback(
          videoId: state.video.id,
          content: event.content,
          timestamp: event.timestamp,
          mentionedUserIds: mentions,
        );
        _analytics.track(AnalyticsEvents.feedbackWritten);
        emit(
          state.copyWith(
            submission: const Loaded(null),
            lastCreated: feedback,
            // 실시간 목록이 먼저 도착했을 수 있어 중복을 걸러낸다
            // 조회 결과와 같은 시점 순서를 지킨다
            feedbacks: Loaded(
              [
                for (final f
                    in state.feedbacks.valueOrNull ?? const <Feedback>[])
                  if (f.id != feedback.id) f,
                feedback,
              ].sortedBy((f) => f.timestamp),
            ),
            focusedFeedbackId: () => feedback.id,
            message: UserMessage.success('댓글이 등록되었습니다'),
          ),
        );
      }
      await _clearHighlight(emit);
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

  void _emitReplyCreated(
    Emitter<VideoDetailState> emit,
    FeedbackComment comment,
  ) {
    final id = comment.feedbackId;
    // 아직 펼친 적 없으면 기존 답글을 모르므로, 비워 두고 펼칠 때 전체를 조회한다
    final loaded = state.replies[id]?.valueOrNull;
    emit(
      state.copyWith(
        submission: const Loaded(null),
        replyTarget: () => null,
        replies: loaded == null
            ? state.replies
            : {
                ...state.replies,
                id: Loaded([...loaded, comment]),
              },
        feedbacks: _updating(
          id,
          (f) => f.copyWith(commentCount: f.commentCount + 1),
        ),
        focusedFeedbackId: () => id,
        message: UserMessage.success('답글이 등록되었습니다'),
      ),
    );
    if (!state.expandedIds.contains(id)) add(RepliesToggled(id));
  }

  Future<void> _onRepliesToggled(
    RepliesToggled event,
    Emitter<VideoDetailState> emit,
  ) async {
    final id = event.feedbackId;
    if (state.expandedIds.contains(id)) {
      emit(state.copyWith(expandedIds: {...state.expandedIds}..remove(id)));
      return;
    }
    emit(state.copyWith(expandedIds: {...state.expandedIds, id}));
    if (state.replies[id] is Loaded<List<FeedbackComment>>) return;
    emit(state.copyWith(replies: {...state.replies, id: const Loading()}));
    try {
      final comments = await _comments.fetchComments(id);
      emit(state.copyWith(replies: {...state.replies, id: Loaded(comments)}));
    } catch (e) {
      emit(
        state.copyWith(
          replies: {...state.replies, id: Failed(AppError.from(e))},
        ),
      );
    }
  }

  Future<void> _onReplyDeleted(
    ReplyDeleted event,
    Emitter<VideoDetailState> emit,
  ) async {
    final id = event.comment.feedbackId;
    try {
      await _comments.deleteComment(event.comment.id);
      emit(
        state.copyWith(
          replies: {
            ...state.replies,
            id: Loaded([
              for (final c
                  in state.replies[id]?.valueOrNull ??
                      const <FeedbackComment>[])
                if (c.id != event.comment.id) c,
            ]),
          },
          feedbacks: _updating(
            id,
            (f) => f.copyWith(
              commentCount: f.commentCount > 0 ? f.commentCount - 1 : 0,
            ),
          ),
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }

  Future<void> _onAcknowledgementToggled(
    AcknowledgementToggled event,
    Emitter<VideoDetailState> emit,
  ) async {
    final feedback = event.feedback;
    // 영상 주인만 체크할 수 있다 (서버 함수도 같은 조건으로 거부한다)
    if (!isUploader || !_acknowledging.add(feedback.id)) return;
    void setAcknowledged(DateTime? date) => emit(
      state.copyWith(
        feedbacks: _updating(
          feedback.id,
          (f) => f.copyWith(acknowledgedAt: () => date),
        ),
      ),
    );
    setAcknowledged(feedback.isAcknowledged ? null : _now());
    try {
      final updated = await _feedbacks.acknowledgeFeedback(
        feedback.id,
        acknowledged: !feedback.isAcknowledged,
      );
      setAcknowledged(updated.acknowledgedAt);
    } catch (_) {
      setAcknowledged(feedback.acknowledgedAt);
      emit(
        state.copyWith(
          message: const UserMessage(
            '확인 표시에 실패했어요. 다시 시도해 주세요.',
            ToastType.error,
          ),
        ),
      );
    } finally {
      _acknowledging.remove(feedback.id);
    }
  }

  Future<void> _onFeedbackDeleted(
    FeedbackDeleted event,
    Emitter<VideoDetailState> emit,
  ) async {
    try {
      await _feedbacks.deleteFeedback(event.feedbackId);
      emit(
        state.copyWith(
          feedbacks: _filtering((f) => f.id != event.feedbackId),
          replyTarget: state.replyTarget?.id == event.feedbackId
              ? () => null
              : null,
          message: UserMessage.success('피드백을 삭제했습니다'),
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }

  Future<void> _onAuthorBlocked(
    FeedbackAuthorBlocked event,
    Emitter<VideoDetailState> emit,
  ) async {
    try {
      await _blocks.blockUser(event.userId, name: event.name);
      // 화면에서 즉시 제거한다 (이후 조회는 서버 RLS가 거른다)
      emit(
        state.copyWith(
          feedbacks: _filtering((f) => f.authorId != event.userId),
          replies: {
            for (final MapEntry(:key, :value) in state.replies.entries)
              key: switch (value) {
                Loaded(value: final comments) => Loaded([
                  for (final c in comments)
                    if (c.authorId != event.userId) c,
                ]),
                _ => value,
              },
          },
          message: UserMessage.success('사용자를 차단했습니다'),
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }

  Future<void> _onVideoDeleteConfirmed(
    VideoDeleteConfirmed event,
    Emitter<VideoDetailState> emit,
  ) async {
    try {
      await _videos.deleteVideo(state.video.id);
      emit(state.copyWith(isVideoDeleted: true));
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
  }

  LoadingState<List<Feedback>> _updating(
    String id,
    Feedback Function(Feedback) update,
  ) => switch (state.feedbacks) {
    Loaded(:final value) => Loaded([
      for (final f in value) f.id == id ? update(f) : f,
    ]),
    final other => other,
  };

  LoadingState<List<Feedback>> _filtering(bool Function(Feedback) test) =>
      switch (state.feedbacks) {
        Loaded(:final value) => Loaded(value.where(test).toList()),
        final other => other,
      };
}
