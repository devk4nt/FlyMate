import 'package:material_ui/material_ui.dart' hide Feedback;

import '../../../core/extensions.dart';
import '../../../domain/entities/feedback.dart';
import '../../design_system/design_system.dart';
import 'feedback_cues.dart';
import 'video_detail_bloc.dart';

/// 내 영상 위에서 받은 피드백을 장면과 함께 넘겨 보는 바.
///
/// 재생 위치에 피드백이 있으면 내용을, 없으면 남은 개수를 보여준다.
class FeedbackReviewBar extends StatelessWidget {
  const FeedbackReviewBar({
    super.key,
    required this.cues,
    required this.state,
    required this.onOpen,
    required this.onAcknowledge,
  });

  final FeedbackCues cues;
  final VideoDetailState state;
  final ValueChanged<Feedback> onOpen;
  final ValueChanged<Feedback> onAcknowledge;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cues,
    builder: (context, _) {
      final active = cues.active;
      return Container(
        padding: const EdgeInsets.fromLTRB(
          FMSpacing.sm,
          FMSpacing.xxs,
          FMSpacing.xxs,
          FMSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: context.colors.secondaryBackground,
          borderRadius: BorderRadius.circular(FMRadius.md),
        ),
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (active != null) _content(context, active),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: active == null
                          ? _summary(context)
                          : AcknowledgeButton(
                              feedback: active,
                              onPressed: () => onAcknowledge(active),
                            ),
                    ),
                  ),
                  if (active != null)
                    Text(
                      '${cues.activeNumber}/${cues.feedbacks.length}',
                      semanticsLabel:
                          '피드백 ${cues.feedbacks.length}개 중 ${cues.activeNumber}번째',
                      style: FMTypography.captionStrong.copyWith(
                        color: context.colors.secondaryLabel,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  _step('이전 피드백', Icons.chevron_left, cues.previous),
                  _step('다음 피드백', Icons.chevron_right, cues.next),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _step(String tooltip, IconData icon, Feedback? target) => IconButton(
    tooltip: tooltip,
    color: Colors.white,
    onPressed: target == null ? null : () => cues.jumpTo(target),
    icon: Icon(icon),
  );

  Widget _summary(BuildContext context) => Text(
    state.pendingCount == 0
        ? '받은 피드백 ${cues.feedbacks.length}개를 모두 확인했어요'
        : '확인할 피드백 ${state.pendingCount}개',
    style: FMTypography.captionStrong.copyWith(color: Colors.white),
  );

  Widget _content(BuildContext context, Feedback feedback) => Semantics(
    button: true,
    hint: '피드백 목록에서 열기',
    child: InkWell(
      onTap: () => onOpen(feedback),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          0,
          FMSpacing.xs,
          FMSpacing.xs,
          FMSpacing.xxs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: FMSpacing.xxs,
          children: [
            Row(
              children: [
                FMProfileImage(
                  url: feedback.authorProfileUrl,
                  name: feedback.authorName,
                  size: 24,
                ),
                const SizedBox(width: FMSpacing.xs),
                Flexible(
                  child: Text(
                    feedback.authorName,
                    overflow: TextOverflow.ellipsis,
                    style: FMTypography.captionStrong.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
                FMVerifiedBadge(userId: feedback.authorId),
                const SizedBox(width: FMSpacing.xs),
                Text(
                  feedback.timestamp.minuteSecond,
                  style: FMTypography.caption.copyWith(
                    color: context.colors.secondaryLabel,
                  ),
                ),
              ],
            ),
            FMMentionText(
              feedback.content,
              maxLines: 3,
              style: FMTypography.feedBody.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 받은 피드백의 확인 표시. 누르면 작성자에게 알림이 간다.
class AcknowledgeButton extends StatelessWidget {
  const AcknowledgeButton({
    super.key,
    required this.feedback,
    required this.onPressed,
  });

  final Feedback feedback;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDone = feedback.isAcknowledged;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: FMSpacing.sm),
        backgroundColor: isDone ? c.border : c.primaryAction,
        foregroundColor: isDone ? c.success : c.onPrimaryAction,
      ),
      onPressed: onPressed,
      icon: Icon(
        isDone ? Icons.check_circle : Icons.check,
        size: FMSizing.iconSm,
      ),
      label: Text(
        isDone ? '확인함' : '확인',
        semanticsLabel: isDone ? '확인 표시 해제' : '피드백 확인 표시',
        style: FMTypography.captionStrong,
      ),
    );
  }
}
