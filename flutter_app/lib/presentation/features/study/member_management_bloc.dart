import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';

sealed class MemberManagementEvent {
  const MemberManagementEvent(this.userId);
  final String userId;
}

final class MemberRemoved extends MemberManagementEvent {
  const MemberRemoved(super.userId);
}

final class OwnershipTransferred extends MemberManagementEvent {
  const OwnershipTransferred(super.userId);
}

class MemberManagementState extends Equatable {
  const MemberManagementState({
    required this.study,
    this.isProcessing = false,
    this.message,
  });

  final Study study;
  final bool isProcessing;
  final UserMessage? message;

  /// 방장을 맨 위에, 나머지는 가입 순서로 정렬한다.
  List<StudyMember> get sortedMembers => [...study.members]
    ..sort((a, b) {
      if (a.role != b.role) return a.role == MemberRole.owner ? -1 : 1;
      return a.joinedAt.compareTo(b.joinedAt);
    });

  MemberManagementState copyWith({
    Study? study,
    bool? isProcessing,
    UserMessage? message,
  }) => MemberManagementState(
    study: study ?? this.study,
    isProcessing: isProcessing ?? this.isProcessing,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [study, isProcessing, message];
}

class MemberManagementBloc
    extends Bloc<MemberManagementEvent, MemberManagementState> {
  MemberManagementBloc({required Study study, required this._studies})
    : super(MemberManagementState(study: study)) {
    on<MemberRemoved>(
      (event, emit) => _run(
        emit,
        () => _studies.removeMember(
          studyId: state.study.id,
          userId: event.userId,
        ),
        (study) => study.copyWith(
          members: [
            for (final m in study.members)
              if (m.userId != event.userId) m,
          ],
        ),
      ),
    );
    on<OwnershipTransferred>(
      (event, emit) => _run(
        emit,
        () => _studies.transferOwnership(
          studyId: state.study.id,
          newOwnerId: event.userId,
        ),
        (study) => study.copyWith(
          ownerId: event.userId,
          members: [
            for (final m in study.members)
              m.copyWith(
                role: m.userId == event.userId
                    ? MemberRole.owner
                    : MemberRole.member,
              ),
          ],
        ),
      ),
    );
  }

  final StudyRepository _studies;

  Future<void> _run(
    Emitter<MemberManagementState> emit,
    Future<void> Function() request,
    Study Function(Study) apply,
  ) async {
    if (state.isProcessing) return;
    emit(state.copyWith(isProcessing: true));
    try {
      await request();
      emit(state.copyWith(isProcessing: false, study: apply(state.study)));
    } catch (e) {
      emit(
        state.copyWith(
          isProcessing: false,
          message: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }
}
