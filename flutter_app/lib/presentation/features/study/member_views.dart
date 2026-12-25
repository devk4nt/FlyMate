import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'join_requests_bloc.dart';
import 'member_management_bloc.dart';
import 'study_form_cubits.dart';

// MARK: - Member management

class MemberManagementPage extends StatelessWidget {
  const MemberManagementPage({super.key});

  static Route<void> route(Study study) => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) => MemberManagementBloc(
        study: study,
        studies: context.read<StudyRepository>(),
      ),
      child: const MemberManagementPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.memberManagement,
    child: Scaffold(
      appBar: AppBar(title: const Text('스터디원 관리')),
      body: MessageListener<MemberManagementBloc, MemberManagementState>(
        selector: (state) => state.message,
        child: BlocBuilder<MemberManagementBloc, MemberManagementState>(
          builder: (context, state) {
            final isOwner = state.study.ownerId == context.currentUserId;
            return Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.all(FMSpacing.md),
                  children: [
                    FMSectionHeader('멤버 ${state.study.memberCount}명'),
                    for (final member in state.sortedMembers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: FMSpacing.xs),
                        child: _MemberRow(
                          member: member,
                          studyId: state.study.id,
                          canManage: isOwner && member.role != MemberRole.owner,
                        ),
                      ),
                  ],
                ),
                if (state.isProcessing)
                  const ColoredBox(
                    color: Colors.black12,
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.studyId,
    required this.canManage,
  });

  final StudyMember member;
  final String studyId;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<MemberManagementBloc>();
    return FMCard(
      onTap: () => showMemberStats(context, member: member, studyId: studyId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MemberIdentity(
            name: member.userName,
            userId: member.userId,
            imageUrl: member.profileImageUrl,
            date: member.joinedAt,
            isOwner: member.role == MemberRole.owner,
          ),
          if (canManage)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () async {
                    if (await showConfirmDialog(
                      context,
                      title: '방장 위임',
                      message: '${member.userName}님에게 방장을 위임하시겠습니까?',
                      confirmTitle: '위임하기',
                    )) {
                      bloc.add(OwnershipTransferred(member.userId));
                    }
                  },
                  child: Text(
                    '방장 위임',
                    semanticsLabel: '${member.userName}님에게 방장 위임',
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.destructive,
                  ),
                  onPressed: () async {
                    if (await showConfirmDialog(
                      context,
                      title: '멤버 내보내기',
                      message: '${member.userName}님을 스터디에서 내보내시겠습니까?',
                      confirmTitle: '내보내기',
                      isDestructive: true,
                    )) {
                      bloc.add(MemberRemoved(member.userId));
                    }
                  },
                  child: Text(
                    '내보내기',
                    semanticsLabel: '${member.userName}님 내보내기',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MemberIdentity extends StatelessWidget {
  const _MemberIdentity({
    required this.name,
    required this.userId,
    required this.imageUrl,
    required this.date,
    this.isOwner = false,
  });

  final String name;
  final String userId;
  final String? imageUrl;
  final DateTime date;
  final bool isOwner;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      FMProfileImage(url: imageUrl, name: name, size: 40),
      const SizedBox(width: FMSpacing.sm),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FMTypography.headline,
                  ),
                ),
                FMVerifiedBadge(userId: userId),
                if (isOwner) ...[
                  const SizedBox(width: FMSpacing.xs),
                  const FMTag('방장'),
                ],
              ],
            ),
            Text(
              date.koreanAbbreviated,
              style: FMTypography.caption.copyWith(
                color: context.colors.secondaryLabel,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

// MARK: - Member stats

Future<void> showMemberStats(
  BuildContext context, {
  required StudyMember member,
  required String studyId,
}) => showFMSheet<void>(
  context,
  builder: (_) => BlocProvider(
    create: (context) => MemberStatsCubit(
      studies: context.read<StudyRepository>(),
      studyId: studyId,
      userId: member.userId,
    )..load(),
    child: _MemberStatsSheet(member),
  ),
);

class _MemberStatsSheet extends StatelessWidget {
  const _MemberStatsSheet(this.member);

  final StudyMember member;

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.memberStats,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        FMSpacing.md,
        0,
        FMSpacing.md,
        FMSpacing.xxl,
      ),
      child: Column(
        children: [
          Text('활동 현황', style: FMTypography.headline),
          const SizedBox(height: FMSpacing.lg),
          FMProfileImage(
            url: member.profileImageUrl,
            name: member.userName,
            size: 64,
          ),
          const SizedBox(height: FMSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(member.userName, style: FMTypography.headline),
              FMVerifiedBadge(userId: member.userId),
              if (member.role == MemberRole.owner) ...[
                const SizedBox(width: FMSpacing.xs),
                const FMTag('방장'),
              ],
            ],
          ),
          const FMSectionHeader('스터디 활동'),
          BlocBuilder<MemberStatsCubit, LoadingState<MemberStats>>(
            builder: (context, state) => LoadingStateView(
              state: state,
              onRetry: context.read<MemberStatsCubit>().load,
              loading: const FMSkeleton(height: 224, radius: FMRadius.lg),
              builder: (stats) => FMStatList([
                (
                  Icons.calendar_today,
                  '참여 시작일',
                  stats.joinedAt.koreanAbbreviated,
                ),
                (Icons.videocam, '올린 영상', '${stats.videosUploadedCount}개'),
                (Icons.drafts, '받은 피드백', '${stats.feedbackReceivedCount}개'),
                (Icons.chat, '남긴 피드백', '${stats.feedbackGivenCount}개'),
              ]),
            ),
          ),
        ],
      ),
    ),
  );
}

// MARK: - Join requests

class JoinRequestsPage extends StatelessWidget {
  const JoinRequestsPage({super.key});

  static Route<void> route(String studyId) => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) => JoinRequestsBloc(
        studies: context.read<StudyRepository>(),
        studyId: studyId,
      )..add(const JoinRequestsLoaded()),
      child: const JoinRequestsPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.joinRequestManagement,
    child: Scaffold(
      appBar: AppBar(title: const Text('참여 요청 관리')),
      body: MessageListener<JoinRequestsBloc, JoinRequestsState>(
        selector: (state) => state.message,
        child: BlocBuilder<JoinRequestsBloc, JoinRequestsState>(
          builder: (context, state) => LoadingStateView(
            state: state.requests,
            onRetry: () => context.read<JoinRequestsBloc>().add(
              const JoinRequestsLoaded(),
            ),
            builder: (requests) => requests.isEmpty
                ? const Center(
                    child: FMEmptyState(
                      icon: Icons.how_to_reg,
                      title: '대기 중인 참여 요청이 없습니다',
                      description: '새로운 참여 요청이 들어오면 여기에 표시됩니다.',
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(FMSpacing.md),
                    children: [
                      FMSectionHeader('대기 중 ${requests.length}건'),
                      for (final request in requests)
                        Padding(
                          padding: const EdgeInsets.only(bottom: FMSpacing.xs),
                          child: _JoinRequestRow(
                            request: request,
                            isProcessing: state.inProgress.contains(request.id),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    ),
  );
}

class _JoinRequestRow extends StatelessWidget {
  const _JoinRequestRow({required this.request, required this.isProcessing});

  final JoinRequest request;
  final bool isProcessing;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<JoinRequestsBloc>();
    return FMCard(
      child: Row(
        children: [
          Expanded(
            child: _MemberIdentity(
              name: request.userName,
              userId: request.userId,
              imageUrl: request.profileImageUrl,
              date: request.createdAt,
            ),
          ),
          if (isProcessing)
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else ...[
            TextButton(
              onPressed: () async {
                if (await showConfirmDialog(
                  context,
                  title: '참여 요청 거절',
                  message:
                      '${request.userName}님의 참여 요청을 거절하시겠습니까?\n거절 후 다시 요청할 수 있습니다.',
                  confirmTitle: '거절',
                  isDestructive: true,
                )) {
                  bloc.add(JoinRequestRejected(request));
                }
              },
              child: Text('거절', semanticsLabel: '${request.userName}님 거절'),
            ),
            FilledButton(
              onPressed: () => bloc.add(JoinRequestApproved(request)),
              child: Text('승인', semanticsLabel: '${request.userName}님 승인'),
            ),
          ],
        ],
      ),
    );
  }
}
