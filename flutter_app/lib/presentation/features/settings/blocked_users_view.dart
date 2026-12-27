import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

class BlockedUsersState extends Equatable {
  const BlockedUsersState({this.users = const Idle(), this.message});

  final LoadingState<List<BlockedUser>> users;
  final UserMessage? message;

  @override
  List<Object?> get props => [users, message];
}

class BlockedUsersCubit extends Cubit<BlockedUsersState> {
  BlockedUsersCubit(this._blocks) : super(const BlockedUsersState());

  final BlockRepository _blocks;

  Future<void> load() async {
    if (state.users.valueOrNull == null) {
      emit(const BlockedUsersState(users: Loading()));
    }
    try {
      final users = await _blocks.fetchBlockedUsers();
      if (!isClosed) emit(BlockedUsersState(users: Loaded(users)));
    } catch (e) {
      if (!isClosed) {
        emit(BlockedUsersState(users: Failed(AppError.from(e))));
      }
    }
  }

  Future<void> unblock(String userId) async {
    try {
      await _blocks.unblockUser(userId);
      if (isClosed) return;
      emit(
        BlockedUsersState(
          users: Loaded([
            for (final user in state.users.valueOrNull ?? const <BlockedUser>[])
              if (user.id != userId) user,
          ]),
          message: UserMessage.success('차단을 해제했습니다'),
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        BlockedUsersState(
          users: state.users,
          message: const UserMessage(
            '차단 해제에 실패했습니다. 다시 시도해 주세요.',
            ToastType.error,
          ),
        ),
      );
    }
  }
}

class BlockedUsersPage extends StatelessWidget {
  const BlockedUsersPage({super.key});

  static Route<void> route() => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) =>
          BlockedUsersCubit(context.read<BlockRepository>())..load(),
      child: const BlockedUsersPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.blockedUsers,
    child: Scaffold(
      appBar: AppBar(title: const Text('차단한 사용자')),
      body: MessageListener<BlockedUsersCubit, BlockedUsersState>(
        selector: (state) => state.message,
        child: BlocBuilder<BlockedUsersCubit, BlockedUsersState>(
          builder: (context, state) {
            final cubit = context.read<BlockedUsersCubit>();
            return LoadingStateView(
              state: state.users,
              onRetry: cubit.load,
              builder: (users) => RefreshIndicator(
                onRefresh: cubit.load,
                child: users.isEmpty
                    ? const FMScrollableFill(
                        child: FMEmptyState(
                          icon: Icons.person_off_outlined,
                          title: '차단한 사용자가 없어요',
                          description: '차단한 사용자의 영상과 피드백은 보이지 않아요',
                        ),
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(FMSpacing.md),
                        itemCount: users.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: FMSpacing.xs),
                        itemBuilder: (_, index) =>
                            _row(context, cubit, users[index]),
                      ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _row(
    BuildContext context,
    BlockedUsersCubit cubit,
    BlockedUser user,
  ) => FMCard(
    child: Row(
      children: [
        FMProfileImage(url: null, name: user.name, size: 40),
        const SizedBox(width: FMSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user.name, style: FMTypography.authorName),
              Text(
                '${user.blockedAt.dotFormatted} 차단',
                style: FMTypography.caption.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => cubit.unblock(user.id),
          child: Text('차단 해제', semanticsLabel: '${user.name}님 차단 해제'),
        ),
      ],
    ),
  );
}
