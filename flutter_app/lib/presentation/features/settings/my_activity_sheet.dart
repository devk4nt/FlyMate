import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

/// 활동 통계 시트. [userId]가 null이면 내 활동을 보여준다.
Future<void> showActivity(
  BuildContext context, {
  String? userId,
  required String name,
  String? imageUrl,
}) => showFMSheet<void>(
  context,
  builder: (_) => BlocProvider(
    create: (context) =>
        ActivityCubit(userId, context.read<UserRepository>())..load(),
    child: TrackedScreen(
      name: Screens.myActivity,
      child: _ActivitySheet(userId: userId, name: name, imageUrl: imageUrl),
    ),
  ),
);

class ActivityCubit extends Cubit<LoadingState<ActivityStats>> {
  ActivityCubit(this._userId, this._users) : super(const Idle());

  final String? _userId;
  final UserRepository _users;

  Future<void> load() async {
    emit(const Loading());
    try {
      final stats = _userId == null
          ? await _users.fetchMyActivityStats()
          : await _users.fetchActivityStats(_userId);
      if (!isClosed) emit(Loaded(stats));
    } catch (e) {
      if (!isClosed) emit(Failed(AppError.from(e)));
    }
  }
}

class _ActivitySheet extends StatelessWidget {
  const _ActivitySheet({
    required this.userId,
    required this.name,
    required this.imageUrl,
  });

  final String? userId;
  final String name;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      FMSpacing.lg,
      0,
      FMSpacing.lg,
      FMSpacing.xl,
    ),
    child: Column(
      children: [
        Text(userId == null ? '나의 활동' : '활동 내역', style: FMTypography.headline),
        const SizedBox(height: FMSpacing.lg),
        FMProfileImage(url: imageUrl, name: name, size: 72),
        const SizedBox(height: FMSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(name, style: FMTypography.title)),
            FMVerifiedBadge(userId: userId),
          ],
        ),
        Text(
          '전체 스터디 활동',
          style: FMTypography.caption.copyWith(
            color: context.colors.secondaryLabel,
          ),
        ),
        const SizedBox(height: FMSpacing.lg),
        BlocBuilder<ActivityCubit, LoadingState<ActivityStats>>(
          builder: (context, state) => LoadingStateView(
            state: state,
            onRetry: context.read<ActivityCubit>().load,
            loading: const FMSkeleton(height: 220, radius: FMRadius.lg),
            builder: (stats) => FMStatList([
              (Icons.groups, '참여 중인 스터디', '${stats.studiesCount}개'),
              (Icons.videocam, '올린 영상', '${stats.videosUploadedCount}개'),
              (
                Icons.move_to_inbox,
                '받은 피드백',
                '${stats.feedbackReceivedCount}개',
              ),
              (Icons.send, '남긴 피드백', '${stats.feedbackGivenCount}개'),
            ]),
          ),
        ),
      ],
    ),
  );
}
