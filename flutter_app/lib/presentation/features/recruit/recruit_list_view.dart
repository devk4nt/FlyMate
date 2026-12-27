import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../settings/my_activity_sheet.dart';
import '../study/study_form_views.dart';
import 'recruit_create_view.dart';
import 'recruit_detail_view.dart';
import 'recruit_list_bloc.dart';

/// 모집 탭
class RecruitListView extends StatelessWidget {
  const RecruitListView({super.key});

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.recruitList,
    child: BlocProvider(
      create: (context) =>
          RecruitListBloc(context.read<RecruitRepository>())
            ..add(const RecruitListStarted()),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: FMRootAppBar(
            '모집',
            actions: [
              IconButton(
                tooltip: '모집 글 작성',
                onPressed: () => _create(context),
                icon: const Icon(Icons.edit_square),
              ),
            ],
          ),
          body: MessageListener<RecruitListBloc, RecruitListState>(
            selector: (state) => state.message,
            child: BlocBuilder<RecruitListBloc, RecruitListState>(
              builder: _content,
            ),
          ),
        ),
      ),
    ),
  );

  static Widget _content(BuildContext context, RecruitListState state) {
    final bloc = context.read<RecruitListBloc>();
    return RefreshIndicator(
      onRefresh: () => bloc.refresh(RecruitListRefreshed.new),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(FMSpacing.md),
            sliver: SliverList.list(
              children: [
                _hero(context),
                const SizedBox(height: FMSpacing.md),
                const FMSectionHeader('모집 글'),
                _FilterBar(state.filter),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              FMSpacing.md,
              0,
              FMSpacing.md,
              FMSpacing.md,
            ),
            sliver: _posts(bloc, state),
          ),
        ],
      ),
    );
  }

  static Widget _posts(RecruitListBloc bloc, RecruitListState state) {
    final posts = state.posts.valueOrNull;
    if (posts == null || posts.isEmpty) {
      return SliverToBoxAdapter(
        child: LoadingStateView(
          state: state.posts,
          onRetry: () => bloc.add(const RecruitListRefreshed()),
          loading: const Column(
            spacing: FMSpacing.sm,
            children: [
              FMSkeleton(height: 148, radius: FMRadius.lg),
              FMSkeleton(height: 148, radius: FMRadius.lg),
            ],
          ),
          builder: (_) => const FMCard(
            child: FMEmptyState(
              icon: Icons.campaign_outlined,
              title: '아직 모집 글이 없어요',
              description: '첫 번째로 스터디원을 모집해보세요.',
            ),
          ),
        ),
      );
    }
    return SliverList.builder(
      itemCount: posts.length + (state.hasMore ? 1 : 0),
      itemBuilder: (context, index) => index == posts.length
          ? FMLoadMoreIndicator(
              onVisible: () => bloc.add(const RecruitListNextPageRequested()),
            )
          : Padding(
              padding: const EdgeInsets.only(bottom: FMSpacing.sm),
              child: RecruitPostCard(
                post: posts[index],
                onTap: () => Navigator.push(
                  context,
                  RecruitDetailPage.route(posts[index], list: bloc),
                ),
              ),
            ),
    );
  }

  static Widget _hero(BuildContext context) => FMCard(
    color: context.colors.supportSurface,
    child: Row(
      children: [
        const FMPracticeSymbol(showsEncouragement: false),
        const SizedBox(width: FMSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('스터디 모집', style: FMTypography.headline),
              Text(
                '함께 연습할 동료를 찾아보세요',
                style: FMTypography.caption.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ],
          ),
        ),
        FMButton(
          title: '글쓰기',
          icon: Icons.edit_square,
          expand: false,
          onPressed: () => _create(context),
        ),
      ],
    ),
  );

  /// 글을 올리면 이어서 스터디방을 만들도록 안내한다.
  static Future<void> _create(BuildContext context) async {
    final bloc = context.read<RecruitListBloc>();
    final post = await Navigator.push(context, RecruitCreatePage.route());
    if (post == null || bloc.isClosed) return;
    bloc.add(RecruitPostCreated(post));
    if (!context.mounted) return;
    final study = await Navigator.push(
      context,
      StudyCreatePage.route(recruitPost: post),
    );
    if (study != null && !bloc.isClosed) {
      bloc.add(RecruitStudyCreated(postId: post.id, studyId: study.id));
    }
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar(this.filter);

  final RecruitPostFilter filter;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<RecruitListBloc>();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: FMSpacing.xs,
        children: [
          FilterChip(
            label: const Text('모집 중'),
            selected: filter.recruitingOnly,
            onSelected: (isSelected) => bloc.add(
              RecruitFilterChanged(
                RecruitPostFilter(
                  recruitingOnly: isSelected,
                  field: filter.field,
                  meetingType: filter.meetingType,
                ),
              ),
            ),
          ),
          _MenuChip(
            title: '분야',
            value: filter.field,
            items: {
              for (final field in RecruitField.values) field: field.displayText,
            },
            onSelected: (field) => bloc.add(
              RecruitFilterChanged(
                RecruitPostFilter(
                  recruitingOnly: filter.recruitingOnly,
                  field: field,
                  meetingType: filter.meetingType,
                ),
              ),
            ),
          ),
          _MenuChip(
            title: '진행 방식',
            value: filter.meetingType,
            items: {
              for (final type in RecruitMeetingType.values)
                type: type.displayText,
            },
            onSelected: (type) => bloc.add(
              RecruitFilterChanged(
                RecruitPostFilter(
                  recruitingOnly: filter.recruitingOnly,
                  field: filter.field,
                  meetingType: type,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuChip<T extends Object> extends StatelessWidget {
  const _MenuChip({
    required this.title,
    required this.value,
    required this.items,
    required this.onSelected,
  });

  final String title;
  final T? value;
  final Map<T, String> items;

  /// '전체'를 고르면 null
  final ValueChanged<T?> onSelected;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      MenuItemButton(
        onPressed: () => onSelected(null),
        child: const Text('전체'),
      ),
      for (final MapEntry(:key, :value) in items.entries)
        MenuItemButton(onPressed: () => onSelected(key), child: Text(value)),
    ],
    builder: (context, controller, _) => FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(items[value] ?? title, semanticsLabel: '$title 필터'),
          Icon(
            Icons.arrow_drop_down,
            size: 18,
            color: value != null ? context.colors.onPrimaryAction : null,
          ),
        ],
      ),
      selected: value != null,
      onSelected: (_) =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}

class RecruitPostCard extends StatelessWidget {
  const RecruitPostCard({super.key, required this.post, required this.onTap});

  final RecruitPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isRecruiting = post.isRecruiting();
    final caption = FMTypography.caption.copyWith(color: c.secondaryLabel);
    final region = post.region?.nonBlankOrNull;
    return FMCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FMTag(
                isRecruiting ? '모집 중' : '모집 마감',
                color: isRecruiting ? null : c.secondaryLabel,
              ),
              const SizedBox(width: FMSpacing.xs),
              Text(post.field.displayText, style: caption),
              const Spacer(),
              Text(post.createdAt.relativeString, style: caption),
            ],
          ),
          const SizedBox(height: FMSpacing.xs),
          Text(
            post.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: FMTypography.headline.copyWith(
              color: isRecruiting ? c.label : c.secondaryLabel,
            ),
          ),
          const SizedBox(height: FMSpacing.xs),
          Wrap(
            spacing: FMSpacing.sm,
            runSpacing: FMSpacing.xxs,
            children: [
              for (final (icon, text) in [
                (
                  Icons.place_outlined,
                  [post.meetingType.displayText, ?region].join(' · '),
                ),
                (Icons.group_outlined, '${post.maxMembers}명'),
                (Icons.event_outlined, '~${post.deadline.koreanFormatted}'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: c.secondaryLabel),
                    const SizedBox(width: FMSpacing.xxxs),
                    Text(text, style: caption),
                  ],
                ),
            ],
          ),
          const SizedBox(height: FMSpacing.xs),
          Row(
            children: [
              Expanded(
                child: FMUserProfileButton(
                  url: post.authorProfileUrl,
                  name: post.authorName,
                  userId: post.authorId,
                  imageSize: 24,
                  onTap: () => showActivity(
                    context,
                    userId: post.authorId,
                    name: post.authorName,
                    imageUrl: post.authorProfileUrl,
                  ),
                ),
              ),
              if (post.commentCount > 0) ...[
                Icon(
                  Icons.chat_bubble_outline,
                  size: 14,
                  color: c.secondaryLabel,
                ),
                const SizedBox(width: FMSpacing.xxs),
                Text(
                  '${post.commentCount}',
                  semanticsLabel: '댓글 ${post.commentCount}개',
                  style: caption,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
