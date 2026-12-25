import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';

sealed class StudyListEvent {
  const StudyListEvent();
}

final class StudyListStarted extends StudyListEvent {
  const StudyListStarted();
}

final class StudyListRefreshed extends StudyListEvent {
  const StudyListRefreshed([this.done]);
  final Completer<void>? done;
}

/// 하위 화면에서 돌아왔을 때 — 피드백할 영상 개수만 갱신한다.
final class QuickFeedbackRefreshed extends StudyListEvent {
  const QuickFeedbackRefreshed();
}

final class JoinRequestCanceled extends StudyListEvent {
  const JoinRequestCanceled(this.request);
  final JoinRequest request;
}

/// 스터디 생성 직후 올린 모집 글을 그 스터디에 연결한다.
final class RecruitPostLinked extends StudyListEvent {
  const RecruitPostLinked({required this.postId, required this.studyId});
  final String postId;
  final String studyId;
}

class StudyListState extends Equatable {
  const StudyListState({
    this.studies = const Idle(),
    this.quickFeedback = const Idle(),
    this.myJoinRequests = const [],
  });

  final LoadingState<List<Study>> studies;
  final LoadingState<QuickFeedbackDashboard> quickFeedback;

  /// 내가 보낸 승인 대기 중인 신청 — 조회에 실패하면 섹션만 숨긴다.
  final List<JoinRequest> myJoinRequests;

  /// 첫 빠른 피드백 요청 전이면 홈 카드를 첫 업로드 유도 모드로 바꾼다.
  bool get awaitingFirstUpload =>
      quickFeedback.valueOrNull?.myRequests.isEmpty ?? false;

  StudyListState copyWith({
    LoadingState<List<Study>>? studies,
    LoadingState<QuickFeedbackDashboard>? quickFeedback,
    List<JoinRequest>? myJoinRequests,
  }) => StudyListState(
    studies: studies ?? this.studies,
    quickFeedback: quickFeedback ?? this.quickFeedback,
    myJoinRequests: myJoinRequests ?? this.myJoinRequests,
  );

  @override
  List<Object?> get props => [studies, quickFeedback, myJoinRequests];
}

class StudyListBloc extends Bloc<StudyListEvent, StudyListState> {
  StudyListBloc({
    required this._studies,
    required this._quickFeedback,
    required this._recruit,
  }) : super(const StudyListState()) {
    on<StudyListStarted>((_, emit) async {
      if (state.studies is! Idle<List<Study>>) return;
      emit(
        state.copyWith(
          studies: const Loading(),
          quickFeedback: const Loading(),
        ),
      );
      await _loadAll(emit);
    });
    on<StudyListRefreshed>((event, emit) async {
      // 로드된 목록은 유지한 채 갱신해 스켈레톤이 깜빡이지 않게 한다
      if (state.studies.valueOrNull == null) {
        emit(state.copyWith(studies: const Loading()));
      }
      await _loadAll(emit);
      event.done?.complete();
    });
    on<QuickFeedbackRefreshed>((_, emit) => _loadQuickFeedback(emit));
    on<JoinRequestCanceled>(_onJoinRequestCanceled);
    on<RecruitPostLinked>((event, _) async {
      try {
        await _recruit.linkStudy(postId: event.postId, studyId: event.studyId);
      } catch (_) {
        // 연결에 실패해도 모집 글은 올라갔고, 글에서 다시 스터디를 연결할 수 있다
      }
    });
  }

  final StudyRepository _studies;
  final QuickFeedbackRepository _quickFeedback;
  final RecruitRepository _recruit;

  Future<void> _loadAll(Emitter<StudyListState> emit) => Future.wait([
    _loadStudies(emit),
    _loadQuickFeedback(emit),
    _loadJoinRequests(emit),
  ]);

  Future<void> _loadStudies(Emitter<StudyListState> emit) async {
    try {
      final studies = await _studies.fetchMyStudies();
      emit(state.copyWith(studies: Loaded(studies)));
    } catch (e) {
      emit(state.copyWith(studies: Failed(AppError.from(e))));
    }
  }

  Future<void> _loadQuickFeedback(Emitter<StudyListState> emit) async {
    try {
      final dashboard = await _quickFeedback.fetchDashboard();
      emit(state.copyWith(quickFeedback: Loaded(dashboard)));
    } catch (e) {
      emit(state.copyWith(quickFeedback: Failed(AppError.from(e))));
    }
  }

  Future<void> _loadJoinRequests(Emitter<StudyListState> emit) async {
    try {
      final requests = await _studies.fetchMyJoinRequests();
      emit(state.copyWith(myJoinRequests: requests));
    } catch (_) {}
  }

  Future<void> _onJoinRequestCanceled(
    JoinRequestCanceled event,
    Emitter<StudyListState> emit,
  ) async {
    // 먼저 목록에서 제거하고, 실패하면 다시 조회해 복구한다
    emit(
      state.copyWith(
        myJoinRequests: [
          for (final r in state.myJoinRequests)
            if (r.id != event.request.id) r,
        ],
      ),
    );
    try {
      await _studies.cancelJoinRequest(event.request.id);
    } catch (_) {
      await _loadJoinRequests(emit);
    }
  }
}
