import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/entities/report.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../report/report_sheet.dart';
import '../settings/my_activity_sheet.dart';
import '../video/video_player_card.dart';
import 'quick_feedback_blocs.dart';

/// 내가 올린 빠른 피드백 요청과 받은 피드백
class QuickFeedbackDetailPage extends StatelessWidget {
  const QuickFeedbackDetailPage({super.key, required this.request});

  static Route<void> route(
    QuickFeedbackRequest request,
    List<QuickFeedbackReview> reviews,
  ) => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) =>
          QuickFeedbackDetailCubit(reviews, context.read<BlockRepository>()),
      child: QuickFeedbackDetailPage(request: request),
    ),
  );

  final QuickFeedbackRequest request;

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.quickFeedbackRequestDetail,
    child: Scaffold(
      appBar: AppBar(title: const Text('요청 상세')),
      body: MessageListener<QuickFeedbackDetailCubit, QuickFeedbackDetailState>(
        selector: (state) => state.message,
        child: BlocBuilder<QuickFeedbackDetailCubit, QuickFeedbackDetailState>(
          builder: (context, state) => ListView(
            padding: const EdgeInsets.all(FMSpacing.md),
            children: [
              if (request.videoUrl case final url?)
                VideoPlayerCard(url: url)
              else
                const FMCard(
                  child: FMEmptyState(
                    icon: Icons.videocam_off,
                    title: '영상을 불러올 수 없어요',
                    description: '잠시 후 다시 확인해주세요.',
                  ),
                ),
              const SizedBox(height: FMSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: FMTag(request.focusArea.title),
              ),
              const SizedBox(height: FMSpacing.xs),
              Text(request.title, style: FMTypography.title),
              if (request.note case final note?)
                Text(
                  note,
                  style: FMTypography.callout.copyWith(
                    color: context.colors.secondaryLabel,
                  ),
                ),
              const SizedBox(height: FMSpacing.lg),
              FMSectionHeader('받은 빠른 피드백 ${state.reviews.length}개'),
              if (state.reviews.isEmpty)
                const FMCard(
                  child: FMEmptyState(
                    icon: Icons.chat_bubble_outline,
                    title: '아직 도착한 피드백이 없어요',
                    description: '피드백이 도착하면 이곳에서 확인할 수 있어요.',
                  ),
                )
              else
                for (final review in state.reviews)
                  Padding(
                    padding: const EdgeInsets.only(bottom: FMSpacing.sm),
                    child: _ReviewCard(review),
                  ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum _ReviewMenu { reportReview, reportUser, block }

class _ReviewCard extends StatelessWidget {
  const _ReviewCard(this.review);

  final QuickFeedbackReview review;

  @override
  Widget build(BuildContext context) => FMCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: FMUserProfileButton(
                url: review.reviewerProfileUrl,
                name: review.reviewerName,
                userId: review.reviewerId,
                onTap: () => showActivity(
                  context,
                  userId: review.reviewerId,
                  name: review.reviewerName,
                  imageUrl: review.reviewerProfileUrl,
                ),
              ),
            ),
            Text(
              review.createdAt.relativeString,
              style: FMTypography.caption.copyWith(
                color: context.colors.secondaryLabel,
              ),
            ),
            PopupMenuButton<_ReviewMenu>(
              tooltip: '피드백 메뉴',
              onSelected: (item) => _onSelected(context, item),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _ReviewMenu.reportReview,
                  child: Text('피드백 신고'),
                ),
                PopupMenuItem(
                  value: _ReviewMenu.reportUser,
                  child: Text('사용자 신고'),
                ),
                PopupMenuItem(value: _ReviewMenu.block, child: Text('사용자 차단')),
              ],
            ),
          ],
        ),
        FMTag(review.focusArea.title),
        for (final (title, text) in [
          ('좋았던 점', review.positiveText),
          ('개선하면 좋을 점', review.improvementText),
        ]) ...[
          const SizedBox(height: FMSpacing.sm),
          Text(
            title,
            style: FMTypography.captionStrong.copyWith(
              color: context.colors.secondaryLabel,
            ),
          ),
          Text(text, style: FMTypography.feedBody),
        ],
      ],
    ),
  );

  Future<void> _onSelected(BuildContext context, _ReviewMenu item) async {
    final cubit = context.read<QuickFeedbackDetailCubit>();
    switch (item) {
      case _ReviewMenu.reportReview:
        final result = await reportContent(
          context,
          type: ReportTargetType.quickFeedbackReview,
          targetId: review.id,
        );
        if (result != null && !cubit.isClosed) cubit.removeReported(review.id);
      case _ReviewMenu.reportUser:
        await reportContent(
          context,
          type: ReportTargetType.user,
          targetId: review.reviewerId,
        );
      case _ReviewMenu.block:
        if (await confirmBlock(context, name: review.reviewerName)) {
          await cubit.blockReviewer(review);
        }
    }
  }
}
