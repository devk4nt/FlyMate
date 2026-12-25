import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../../services/video_processor.dart';
import 'video_upload_bloc.dart';

/// 연습 영상을 올린다. 업로드했으면 true로 닫힌다.
class VideoUploadPage extends StatelessWidget {
  const VideoUploadPage({super.key});

  static Route<bool> route(UploadDestination destination) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BlocProvider(
      create: (context) => VideoUploadBloc(
        destination: destination,
        videos: context.read<VideoRepository>(),
        quickFeedback: context.read<QuickFeedbackRepository>(),
        processor: context.read<VideoProcessor>(),
        analytics: context.read<Analytics>(),
      ),
      child: const VideoUploadPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.videoUpload,
    child: BlocConsumer<VideoUploadBloc, VideoUploadState>(
      listenWhen: (previous, current) => previous.status != current.status,
      listener: (context, state) {
        if (state.status == UploadStatus.completed) {
          Navigator.pop(context, true);
        }
      },
      builder: (context, state) {
        final bloc = context.read<VideoUploadBloc>();
        final isBusy =
            state.status == UploadStatus.uploading ||
            state.status == UploadStatus.processing;
        return PopScope(
          // 업로드 중에 화면을 닫아 결과를 알 수 없게 되는 것을 막는다
          canPop: state.status != UploadStatus.uploading,
          child: AbsorbPointer(
            absorbing: isBusy,
            child: FMFormScaffold(
              title: state.isQuickFeedback ? '빠른 피드백 요청' : '영상 업로드',
              bottom: FMButton(
                title: state.isQuickFeedback ? '피드백 요청하기' : '영상 업로드',
                isLoading: state.status == UploadStatus.uploading,
                onPressed: state.isValid
                    ? () => bloc.add(const UploadSubmitted())
                    : null,
              ),
              children: [
                FMIntroHeader(
                  icon: Icons.videocam,
                  title: state.isQuickFeedback
                      ? '스터디 없이 바로 피드백'
                      : '연습 영상을 공유해요',
                  description: state.isQuickFeedback
                      ? '1분 이내 영상을 올리면 서로 다른 두 명이 피드백해요.'
                      : '3분 이내 영상을 올리고 구체적인 피드백을 받아보세요.',
                ),
                FMFormCard(
                  title: '영상 선택',
                  step: '01',
                  children: [_VideoPicker(state)],
                ),
                FMFormCard(
                  title: '영상 정보',
                  step: '02',
                  children: [
                    FMTextField(
                      title: '제목',
                      placeholder: '예: 대한항공 1분 자기소개 연습',
                      onChanged: (value) =>
                          bloc.add(UploadFormChanged(title: value)),
                    ),
                  ],
                ),
                FMFormCard(
                  title: '코칭 노트',
                  step: '03 · 선택',
                  children: [
                    if (state.isQuickFeedback)
                      _FocusAreaPicker(state.focusArea)
                    else
                      FMTextField(
                        title: '촬영 포인트',
                        placeholder: '표정, 시선 처리 등 중점적으로 연습한 부분',
                        minLines: 3,
                        maxLines: 6,
                        onChanged: (value) =>
                            bloc.add(UploadFormChanged(focusPoints: value)),
                      ),
                    FMTextField(
                      title: '피드백 요청',
                      placeholder: state.isQuickFeedback
                          ? '피드백 참여자에게 구체적으로 묻고 싶은 내용'
                          : '스터디원에게 구체적으로 묻고 싶은 내용',
                      minLines: 3,
                      maxLines: 6,
                      onChanged: (value) =>
                          bloc.add(UploadFormChanged(feedbackRequest: value)),
                    ),
                  ],
                ),
                if (state.status == UploadStatus.uploading)
                  _UploadProgress(state.progress),
                if (state.error case final error?) FMErrorCard(error.message),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _VideoPicker extends StatelessWidget {
  const _VideoPicker(this.state);

  final VideoUploadState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final video = state.video;
    final isProcessing = state.status == UploadStatus.processing;
    return Column(
      children: [
        Semantics(
          button: true,
          label: video == null ? '보관함에서 영상 선택' : '영상 다시 선택',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(FMRadius.md),
            onTap: () => _pick(context),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(FMRadius.md),
                  border: Border.all(
                    width: 1.5,
                    color: video == null
                        ? c.accent.withValues(alpha: 0.28)
                        : FMColors.success.withValues(alpha: 0.65),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(FMRadius.md),
                  child: isProcessing
                      ? _placeholder(
                          context,
                          const CircularProgressIndicator(),
                          '영상 처리 중...',
                          null,
                        )
                      : video == null
                      ? _placeholder(
                          context,
                          Icon(
                            Icons.video_call,
                            size: 40,
                            color: c.supportAccent,
                          ),
                          '보관함에서 영상 선택',
                          'MOV 또는 MP4 · 최대 ${state.destination.maximumDuration.inMinutes}분 · 50MB',
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            if (video.thumbnail case final bytes?)
                              Image.memory(bytes, fit: BoxFit.cover),
                            const ColoredBox(color: Colors.black26),
                            const Icon(
                              Icons.check_circle,
                              size: 48,
                              color: Colors.white,
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
        if (video != null)
          Padding(
            padding: const EdgeInsets.only(top: FMSpacing.sm),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  size: 16,
                  color: FMColors.success,
                ),
                const SizedBox(width: FMSpacing.xxs),
                Expanded(
                  child: Text('영상 선택 완료', style: FMTypography.captionStrong),
                ),
                Text(
                  video.duration.minuteSecond,
                  style: FMTypography.captionStrong.copyWith(
                    color: c.secondaryLabel,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _placeholder(
    BuildContext context,
    Widget icon,
    String title,
    String? description,
  ) => ColoredBox(
    color: context.colors.supportSurface,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(height: FMSpacing.sm),
        Text(title, style: FMTypography.headline),
        if (description != null)
          Text(
            description,
            style: FMTypography.caption.copyWith(
              color: context.colors.secondaryLabel,
            ),
          ),
      ],
    ),
  );

  Future<void> _pick(BuildContext context) async {
    final bloc = context.read<VideoUploadBloc>();
    final processor = context.read<VideoProcessor>();
    final maximum = state.destination.maximumDuration;
    try {
      final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (picked == null || !context.mounted) return;
      final total = await processor.durationOf(picked.path);
      var start = Duration.zero;
      if (total > maximum) {
        if (!context.mounted) return;
        final selected = await showFMSheet<Duration>(
          context,
          builder: (_) => _TrimSheet(total: total, maximum: maximum),
        );
        if (selected == null) return;
        start = selected;
      }
      bloc.add(VideoPicked(picked.path, start: start));
    } catch (e) {
      if (context.mounted) {
        showToast(context, AppError.from(e).message, type: ToastType.error);
      }
    }
  }
}

/// 최대 길이를 넘는 영상에서 사용할 구간의 시작 지점을 고른다.
class _TrimSheet extends StatefulWidget {
  const _TrimSheet({required this.total, required this.maximum});

  final Duration total;
  final Duration maximum;

  @override
  State<_TrimSheet> createState() => _TrimSheetState();
}

class _TrimSheetState extends State<_TrimSheet> {
  var _start = 0.0;

  @override
  Widget build(BuildContext context) {
    final maxStart = max(
      1,
      (widget.total - widget.maximum).inSeconds,
    ).toDouble();
    final start = Duration(seconds: _start.round());
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        FMSpacing.lg,
        0,
        FMSpacing.lg,
        FMSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('사용할 구간 선택', style: FMTypography.headline),
          const SizedBox(height: FMSpacing.xs),
          Text(
            '영상이 ${widget.maximum.inMinutes}분보다 길어요. 피드백 받을 구간의 시작 지점을 골라주세요.',
            textAlign: TextAlign.center,
            style: FMTypography.callout.copyWith(
              color: context.colors.secondaryLabel,
            ),
          ),
          const SizedBox(height: FMSpacing.md),
          Slider(
            value: _start,
            max: maxStart,
            semanticFormatterCallback: (value) =>
                '${Duration(seconds: value.round()).minuteSecond}부터',
            onChanged: (value) => setState(() => _start = value),
          ),
          Text(
            '${start.minuteSecond} ~ ${(start + widget.maximum).minuteSecond}',
            style: FMTypography.headline,
          ),
          const SizedBox(height: FMSpacing.lg),
          FMButton(
            title: '이 구간 사용하기',
            onPressed: () => Navigator.pop(context, start),
          ),
        ],
      ),
    );
  }
}

class _FocusAreaPicker extends StatelessWidget {
  const _FocusAreaPicker(this.selected);

  final QuickFeedbackFocusArea selected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('집중해서 봐주세요', style: FMTypography.authorName),
      const SizedBox(height: FMSpacing.xs),
      Wrap(
        spacing: FMSpacing.xs,
        runSpacing: FMSpacing.xs,
        children: [
          for (final area in QuickFeedbackFocusArea.values)
            ChoiceChip(
              label: Text(area.title),
              selected: area == selected,
              onSelected: (_) => context.read<VideoUploadBloc>().add(
                UploadFormChanged(focusArea: area),
              ),
            ),
        ],
      ),
    ],
  );
}

class _UploadProgress extends StatelessWidget {
  const _UploadProgress(this.progress);

  final double progress;

  @override
  Widget build(BuildContext context) => FMCard(
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: Text('업로드 중', style: FMTypography.headline)),
            Text(
              '${(progress * 100).floor()}%',
              style: FMTypography.captionStrong,
            ),
          ],
        ),
        const SizedBox(height: FMSpacing.sm),
        LinearProgressIndicator(value: progress),
      ],
    ),
  );
}
