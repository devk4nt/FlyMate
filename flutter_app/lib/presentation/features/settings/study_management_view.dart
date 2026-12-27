import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

class StudyManagementCubit extends Cubit<LoadingState<List<Study>>> {
  StudyManagementCubit(this._studies) : super(const Idle());

  final StudyRepository _studies;

  Future<void> load() async {
    if (state.valueOrNull == null) emit(const Loading());
    try {
      final studies = await _studies.fetchMyStudies();
      if (!isClosed) emit(Loaded(studies));
    } catch (e) {
      if (!isClosed) emit(Failed(AppError.from(e)));
    }
  }

  /// 실패하면 화면에서 알릴 오류를 돌려준다.
  Future<AppError?> leave(String studyId) async {
    try {
      await _studies.leaveStudy(studyId);
    } catch (e) {
      return AppError.from(e);
    }
    await load();
    return null;
  }
}

class StudyManagementPage extends StatelessWidget {
  const StudyManagementPage({super.key});

  static Route<void> route() => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) =>
          StudyManagementCubit(context.read<StudyRepository>())..load(),
      child: const StudyManagementPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.studyManagement,
    child: Scaffold(
      appBar: AppBar(title: const Text('스터디 관리')),
      body: BlocBuilder<StudyManagementCubit, LoadingState<List<Study>>>(
        builder: (context, state) {
          final cubit = context.read<StudyManagementCubit>();
          return LoadingStateView(
            state: state,
            onRetry: cubit.load,
            builder: (studies) => RefreshIndicator(
              onRefresh: cubit.load,
              child: studies.isEmpty
                  ? const FMScrollableFill(
                      child: FMEmptyState(
                        icon: Icons.groups_outlined,
                        title: '관리할 스터디가 없어요',
                        description: '스터디에 참여하면 여기에서 관리할 수 있어요.',
                      ),
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(FMSpacing.md),
                      children: [
                        FMIntroHeader(
                          icon: Icons.groups,
                          title: '참여 중인 스터디 ${studies.length}개',
                          description: '더 이상 참여하지 않는 스터디를 정리할 수 있어요',
                        ),
                        const SizedBox(height: FMSpacing.md),
                        for (final study in studies)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: FMSpacing.sm,
                            ),
                            child: _StudyCard(study),
                          ),
                      ],
                    ),
            ),
          );
        },
      ),
    ),
  );
}

class _StudyCard extends StatelessWidget {
  const _StudyCard(this.study);

  final Study study;

  @override
  Widget build(BuildContext context) {
    final isOwner = study.ownerId == context.currentUserId;
    final deletesStudy = isOwner && study.memberCount <= 1;
    return FMCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(study.name, style: FMTypography.headline),
                Text(
                  '${isOwner ? '방장' : '멤버'} · ${study.memberCount}명',
                  style: FMTypography.caption.copyWith(
                    color: context.colors.secondaryLabel,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.colors.destructive,
            ),
            onPressed: () => _leave(context, isOwner: isOwner),
            child: Text(deletesStudy ? '스터디 삭제' : '스터디 탈퇴'),
          ),
        ],
      ),
    );
  }

  Future<void> _leave(BuildContext context, {required bool isOwner}) async {
    final cubit = context.read<StudyManagementCubit>();
    // 팀장 탈퇴는 서버가 판정하지만(혼자면 삭제, 멤버가 있으면 거부) 결과를 미리 안내한다
    if (isOwner && study.memberCount > 1) {
      return _showNotice(
        context,
        '팀장 위임 필요',
        '팀장은 다른 멤버에게 팀장을 위임한 후 탈퇴할 수 있습니다. 스터디의 멤버 관리에서 팀장을 위임해주세요.',
      );
    }
    final isConfirmed = await showConfirmDialog(
      context,
      title: isOwner ? '스터디 삭제' : '스터디 탈퇴',
      message: isOwner
          ? '팀장이 탈퇴하면 스터디가 삭제됩니다. 올라온 영상과 피드백·댓글이 모두 사라지며 되돌릴 수 없습니다. 정말 삭제하시겠습니까?'
          : '탈퇴하면 이 스터디에 올린 영상과 작성한 피드백·댓글이 모두 삭제됩니다. 정말 탈퇴하시겠습니까?',
      confirmTitle: isOwner ? '삭제' : '탈퇴',
      isDestructive: true,
    );
    if (!isConfirmed) return;
    final error = await cubit.leave(study.id);
    if (error != null && context.mounted) {
      await _showNotice(context, '스터디 탈퇴 실패', error.message);
    }
  }

  Future<void> _showNotice(
    BuildContext context,
    String title,
    String message,
  ) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('확인'),
        ),
      ],
    ),
  );
}
