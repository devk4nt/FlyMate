import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';

sealed class JoinRequestsEvent {
  const JoinRequestsEvent();
}

final class JoinRequestsLoaded extends JoinRequestsEvent {
  const JoinRequestsLoaded();
}

final class JoinRequestApproved extends JoinRequestsEvent {
  const JoinRequestApproved(this.request);
  final JoinRequest request;
}

final class JoinRequestRejected extends JoinRequestsEvent {
  const JoinRequestRejected(this.request);
  final JoinRequest request;
}

class JoinRequestsState extends Equatable {
  const JoinRequestsState({
    this.requests = const Idle(),
    this.inProgress = const {},
    this.message,
  });

  final LoadingState<List<JoinRequest>> requests;
  final Set<String> inProgress;
  final UserMessage? message;

  JoinRequestsState copyWith({
    LoadingState<List<JoinRequest>>? requests,
    Set<String>? inProgress,
    UserMessage? message,
  }) => JoinRequestsState(
    requests: requests ?? this.requests,
    inProgress: inProgress ?? this.inProgress,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [requests, inProgress, message];
}

/// 방장이 가입 신청을 승인·거절한다.
class JoinRequestsBloc extends Bloc<JoinRequestsEvent, JoinRequestsState> {
  JoinRequestsBloc({required this._studies, required this._studyId})
    : super(const JoinRequestsState()) {
    on<JoinRequestsLoaded>(_onLoaded);
    on<JoinRequestApproved>(
      (event, emit) =>
          _resolve(event.request.id, _studies.approveJoinRequest, emit),
    );
    on<JoinRequestRejected>(
      (event, emit) =>
          _resolve(event.request.id, _studies.rejectJoinRequest, emit),
    );
  }

  final StudyRepository _studies;
  final String _studyId;

  Future<void> _onLoaded(
    JoinRequestsLoaded event,
    Emitter<JoinRequestsState> emit,
  ) async {
    emit(state.copyWith(requests: const Loading()));
    try {
      final requests = await _studies.fetchPendingRequests(_studyId);
      emit(state.copyWith(requests: Loaded(requests)));
    } catch (e) {
      emit(state.copyWith(requests: Failed(AppError.from(e))));
    }
  }

  Future<void> _resolve(
    String id,
    Future<void> Function(String) action,
    Emitter<JoinRequestsState> emit,
  ) async {
    if (state.inProgress.contains(id)) return;
    emit(state.copyWith(inProgress: {...state.inProgress, id}));
    try {
      await action(id);
      emit(
        state.copyWith(
          inProgress: {...state.inProgress}..remove(id),
          requests: Loaded([
            for (final r in state.requests.valueOrNull ?? const <JoinRequest>[])
              if (r.id != id) r,
          ]),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          inProgress: {...state.inProgress}..remove(id),
          message: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }
}
