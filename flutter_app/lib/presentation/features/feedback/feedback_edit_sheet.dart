import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/feedback.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

/// 피드백 본문을 고친다. 저장하면 수정된 피드백을 돌려준다.
Future<Feedback?> showFeedbackEdit(BuildContext context, Feedback feedback) =>
    showFMSheet<Feedback>(
      context,
      builder: (_) => BlocProvider(
        create: (context) =>
            FeedbackEditCubit(feedback, context.read<FeedbackRepository>()),
        child: TrackedScreen(
          name: Screens.feedbackEdit,
          child: _FeedbackEditSheet(feedback),
        ),
      ),
    );

/// 저장 상태. [Loaded]의 값은 서버에 저장된 피드백이다.
class FeedbackEditCubit extends Cubit<LoadingState<Feedback>> {
  FeedbackEditCubit(this._feedback, this._feedbacks) : super(const Idle());

  final Feedback _feedback;
  final FeedbackRepository _feedbacks;

  Future<void> save(String content) async {
    if (state.isLoading) return;
    emit(const Loading());
    try {
      final saved = await _feedbacks.updateFeedback(_feedback.id, content);
      if (!isClosed) emit(Loaded(saved));
    } catch (e) {
      if (!isClosed) emit(Failed(AppError.from(e)));
    }
  }
}

class _FeedbackEditSheet extends StatefulWidget {
  const _FeedbackEditSheet(this.feedback);

  final Feedback feedback;

  @override
  State<_FeedbackEditSheet> createState() => _FeedbackEditSheetState();
}

class _FeedbackEditSheetState extends State<_FeedbackEditSheet> {
  late var _content = widget.feedback.content;

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<FeedbackEditCubit, LoadingState<Feedback>>(
    listener: (context, state) {
      if (state case Loaded(:final value)) Navigator.pop(context, value);
    },
    builder: (context, state) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        FMSpacing.lg,
        0,
        FMSpacing.lg,
        FMSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('피드백 수정', style: FMTypography.title),
          const SizedBox(height: FMSpacing.md),
          FMTextField(
            title: '영상 ${widget.feedback.timestamp.minuteSecond}',
            placeholder: '피드백 내용을 입력하세요',
            initialValue: widget.feedback.content,
            minLines: 5,
            maxLines: 10,
            maxLength: AppConstants.maxFeedbackLength,
            autofocus: true,
            onChanged: (value) => setState(() => _content = value),
          ),
          if (state case Failed(:final error)) ...[
            const SizedBox(height: FMSpacing.sm),
            FMErrorCard(error.message),
          ],
          const SizedBox(height: FMSpacing.md),
          FMButton(
            title: '저장',
            isLoading: state.isLoading,
            onPressed: _content.isBlank || _content == widget.feedback.content
                ? null
                : () => context.read<FeedbackEditCubit>().save(_content.trim()),
          ),
        ],
      ),
    ),
  );
}
