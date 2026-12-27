import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../services/analytics.dart';

/// 초대 코드로 가입을 신청한다. 상태는 신청 결과의 로딩 상태다.
class JoinStudyCubit extends Cubit<LoadingState<JoinRequest>> {
  JoinStudyCubit({required this._studies, required this._analytics})
    : super(const Idle());

  final StudyRepository _studies;
  final Analytics _analytics;

  Future<void> submit(String inviteCode) async {
    if (state.isLoading) return;
    emit(const Loading());
    try {
      final request = await _studies.requestJoinByCode(inviteCode);
      _analytics.track(AnalyticsEvents.studyJoinRequested, {
        'source': 'invite_code',
      });
      emit(Loaded(request));
    } catch (e) {
      emit(Failed(AppError.from(e)));
    }
  }

  /// 코드를 고치기 시작하면 이전 오류를 지운다.
  void codeEdited() {
    if (state is Failed<JoinRequest>) emit(const Idle());
  }
}

/// 스터디를 만든다. 상태는 생성된 스터디의 로딩 상태다.
class StudyCreateCubit extends Cubit<LoadingState<Study>> {
  StudyCreateCubit(this._studies) : super(const Idle());

  final StudyRepository _studies;

  Future<void> submit({
    required String name,
    required String description,
    required int maxMembers,
  }) async {
    if (state.isLoading) return;
    emit(const Loading());
    try {
      emit(
        Loaded(
          await _studies.createStudy(
            name: name,
            description: description,
            maxMembers: maxMembers,
          ),
        ),
      );
    } catch (e) {
      emit(Failed(AppError.from(e)));
    }
  }
}

/// 멤버 한 명의 스터디 활동 통계
class MemberStatsCubit extends Cubit<LoadingState<MemberStats>> {
  MemberStatsCubit({
    required this._studies,
    required this._studyId,
    required this._userId,
  }) : super(const Loading());

  final StudyRepository _studies;
  final String _studyId;
  final String _userId;

  Future<void> load() async {
    emit(const Loading());
    try {
      emit(
        Loaded(
          await _studies.fetchMemberStats(studyId: _studyId, userId: _userId),
        ),
      );
    } catch (e) {
      emit(Failed(AppError.from(e)));
    }
  }
}
