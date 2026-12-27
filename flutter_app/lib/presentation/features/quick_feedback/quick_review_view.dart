import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/entities/report.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../report/report_sheet.dart';
import '../settings/my_activity_sheet.dart';
import '../video/video_player_card.dart';
import 'quick_feedback_blocs.dart';

/// 배정받은 영상에 빠른 피드백을 쓴다. 닫힐 때 허브에서 보여줄 안내를 돌려준다.
class QuickReviewPage extends StatelessWidget {
  const QuickReviewPage({super.key, required this.claimed});

  static Route<UserMessage> route(ClaimedQuickFeedback claimed) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BlocProvider(
          create: (context) => QuickReviewCubit(
            claimed: claimed,
            quickFeedback: context.read<QuickFeedbackRepository>(),
            blocks: context.read<BlockRepository>(),
          ),
          child: QuickReviewPage(claimed: claimed),
        ),
      );

  final ClaimedQuickFeedback claimed;

  @override
  Widget build(BuildContext context) {
    final request = claimed.request;
    return MultiBlocListener(
      listeners: [
        BlocListener<QuickReviewCubit, QuickReviewState>(
          listenWhen: (previous, current) =>
              previous.closingMessage != current.closingMessage,
          listener: (context, state) =>
              Navigator.pop(context, state.closingMessage),
        ),
        BlocListener<QuickReviewCubit, QuickReviewState>(
          listenWhen: (previous, current) =>
              !identical(previous.error, current.error),
          listener: (context, state) =>
              showToast(context, state.error!.text, type: ToastType.error),
        ),
      ],
      child: BlocBuilder<QuickReviewCubit, QuickReviewState>(
        builder: (context, state) {
          final cubit = context.read<QuickReviewCubit>();
          return FMFormScaffold(
            title: '피드백 작성',
            actions: [_menu(context, cubit)],
            bottom: FMButton(
              title: '피드백 제출',
              isLoading: state.isSubmitting,
              onPressed: state.isValid ? cubit.submit : null,
            ),
            children: [
              if (request.videoUrl case final url?)
                VideoPlayerCard(url: url, autoplay: true),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FMUserProfileButton(
                    url: request.uploaderProfileUrl,
                    name: request.uploaderName,
                    userId: request.uploaderId,
                    onTap: () => showActivity(
                      context,
                      userId: request.uploaderId,
                      name: request.uploaderName,
                      imageUrl: request.uploaderProfileUrl,
                    ),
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
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('피드백 항목', style: FMTypography.headline),
                  const SizedBox(height: FMSpacing.xs),
                  Wrap(
                    spacing: FMSpacing.xs,
                    children: [
                      for (final area in QuickFeedbackFocusArea.values)
                        ChoiceChip(
                          label: Text(area.title),
                          selected: area == state.focusArea,
                          onSelected: (_) => cubit.change(focusArea: area),
                        ),
                    ],
                  ),
                ],
              ),
              FMTextField(
                title: '좋았던 점',
                placeholder: '잘한 부분을 구체적으로 알려주세요',
                minLines: 4,
                maxLines: 8,
                onChanged: (text) => cubit.change(positive: text),
              ),
              FMTextField(
                title: '개선하면 좋을 점',
                placeholder: '다음 연습에 도움이 될 점을 알려주세요',
                minLines: 4,
                maxLines: 8,
                onChanged: (text) => cubit.change(improvement: text),
              ),
              Text(
                '각 항목을 ${QuickReviewState.minimumLength}자 이상 작성하면 상대에게 큰 도움이 돼요.',
                style: FMTypography.caption.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _menu(BuildContext context, QuickReviewCubit cubit) {
    final request = claimed.request;
    return PopupMenuButton<void>(
      tooltip: '신고 및 차단',
      itemBuilder: (_) => [
        PopupMenuItem(
          onTap: () async {
            final result = await showReportSheet(
              context,
              type: ReportTargetType.quickFeedbackRequest,
              targetId: request.id,
            );
            if (result == null || cubit.isClosed) return;
            await cubit.leaveAfterReport(
              alreadyReported: result == ReportResult.alreadyReported,
            );
          },
          child: const Text('영상 신고'),
        ),
        PopupMenuItem(
          onTap: () => reportContent(
            context,
            type: ReportTargetType.user,
            targetId: request.uploaderId,
          ),
          child: const Text('사용자 신고'),
        ),
        PopupMenuItem(
          onTap: () async {
            if (await confirmBlock(
              context,
              name: request.uploaderName,
              message: '차단하면 이 영상 배정이 취소되고, 앞으로 서로의 빠른 피드백 콘텐츠가 표시되지 않아요.',
            )) {
              await cubit.blockUploader();
            }
          },
          child: const Text('사용자 차단'),
        ),
      ],
    );
  }
}
