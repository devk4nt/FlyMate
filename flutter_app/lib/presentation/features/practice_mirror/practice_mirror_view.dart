import 'dart:async';

import 'package:app_settings/app_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../../services/notifications_service.dart';
import 'practice_mirror_bloc.dart';
import 'smile_camera.dart';
import 'smile_report.dart';

/// 전면 카메라로 미소 유지율을 재는 연습 거울
class PracticeMirrorPage extends StatelessWidget {
  const PracticeMirrorPage({super.key});

  static Route<void> route() => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const PracticeMirrorPage(),
  );

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) => PracticeMirrorBloc(
      preferences: context.read<SharedPreferencesAsync>(),
      notifications: context.read<LocalNotifications>(),
      analytics: context.read<Analytics>(),
    ),
    child: const TrackedScreen(
      name: Screens.practiceMirror,
      child: _PracticeMirrorBody(),
    ),
  );
}

class _PracticeMirrorBody extends StatefulWidget {
  const _PracticeMirrorBody();

  @override
  State<_PracticeMirrorBody> createState() => _PracticeMirrorBodyState();
}

class _PracticeMirrorBodyState extends State<_PracticeMirrorBody> {
  late final _camera = SmileCamera(
    onAnalyzed: (score) {
      if (mounted) context.read<PracticeMirrorBloc>().add(FaceAnalyzed(score));
    },
  );

  @override
  void initState() {
    super.initState();
    // 화면을 만지지 않고 연습하는 동안 꺼지지 않게 한다
    unawaited(WakelockPlus.enable());
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable());
    _camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light,
    child: Theme(
      data: FMTheme.dark,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: BlocConsumer<PracticeMirrorBloc, PracticeMirrorState>(
          listenWhen: (previous, current) =>
              !previous.requestsReview && current.requestsReview,
          listener: (_, _) => unawaited(InAppReview.instance.requestReview()),
          builder: (context, state) => ListenableBuilder(
            listenable: _camera,
            builder: (context, _) {
              final controller = _camera.controller;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (controller != null)
                    ExcludeSemantics(
                      child: SmileCameraPreview(
                        controller: controller,
                        isMirrored: state.isMirrored,
                      ),
                    )
                  else
                    _CameraNotice(_camera.status),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(FMSpacing.md),
                      child: Column(
                        children: [
                          _TopBar(state),
                          const Spacer(),
                          if (controller != null ||
                              state.phase == PracticePhase.finished)
                            Flexible(
                              flex: 8,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: _panel(state),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _panel(PracticeMirrorState state) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(maxWidth: FMSizing.formWidth),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(FMRadius.md),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(FMSpacing.md),
      child: switch (state.phase) {
        PracticePhase.ready => _ReadyPanel(state),
        PracticePhase.measuring => _MeasuringPanel(state),
        PracticePhase.finished => _ReportPanel(state),
      },
    ),
  );
}

class _CameraNotice extends StatelessWidget {
  const _CameraNotice(this.status);

  final SmileCameraStatus status;

  @override
  Widget build(BuildContext context) => Center(
    child: switch (status) {
      SmileCameraStatus.permissionDenied => FMEmptyState(
        icon: Icons.no_photography,
        title: '카메라 권한이 필요해요',
        description: '미소를 측정하려면 기기 설정에서 카메라를 허용해 주세요.',
        actionTitle: '설정 열기',
        onAction: AppSettings.openAppSettings,
      ),
      SmileCameraStatus.unavailable => const FMEmptyState(
        icon: Icons.face_retouching_off,
        title: '전면 카메라를 사용할 수 없어요',
        description: '다른 앱이 카메라를 쓰고 있다면 종료한 뒤 다시 열어 주세요.',
      ),
      _ => const CircularProgressIndicator(color: Colors.white),
    },
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar(this.state);

  final PracticeMirrorState state;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.black54,
            ),
            onPressed: () =>
                context.read<PracticeMirrorBloc>().add(const MirrorToggled()),
            icon: const Icon(Icons.flip, size: 18),
            label: const Text('좌우반전'),
          ),
          IconButton.filled(
            tooltip: '연습 거울 닫기',
            style: IconButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.black54,
            ),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      if (state.phase == PracticePhase.measuring)
        Semantics(
          label: '측정 경과 시간',
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: FMSpacing.sm,
              vertical: FMSpacing.xs,
            ),
            decoration: const ShapeDecoration(
              color: Colors.black54,
              shape: StadiumBorder(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, size: 8, color: Colors.red),
                const SizedBox(width: FMSpacing.xs),
                Text(
                  state.measuredDuration.minuteSecond,
                  style: FMTypography.authorName.copyWith(
                    color: Colors.white,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _ReadyPanel extends StatelessWidget {
  const _ReadyPanel(this.state);

  final PracticeMirrorState state;

  @override
  Widget build(BuildContext context) => Column(
    spacing: FMSpacing.xs,
    children: [
      Text(
        '얼굴을 화면에 맞추고 시작을 눌러주세요',
        textAlign: TextAlign.center,
        style: FMTypography.headline.copyWith(color: Colors.white),
      ),
      Text(
        state.showsShortSessionNotice
            ? '리포트는 ${PracticeMirrorConstants.minimumReportDuration.inSeconds}초 이상 연습했을 때 만들어져요'
            : '측정 중 미소 강도와 유지율을 기록해 리포트로 보여드려요',
        textAlign: TextAlign.center,
        style: FMTypography.feedBody.copyWith(
          color: state.showsShortSessionNotice
              ? FMColors.dark.attention
              : Colors.white70,
        ),
      ),
      // 심사·법적 고지 — 카메라 기능 첫 화면에 항상 노출한다
      Text(
        '얼굴 데이터는 기기 안에서만 처리되며 저장·전송되지 않아요',
        textAlign: TextAlign.center,
        style: FMTypography.caption.copyWith(color: Colors.white60),
      ),
      const SizedBox(height: FMSpacing.xs),
      FMButton(
        title: '시작',
        icon: Icons.play_arrow,
        onPressed: () =>
            context.read<PracticeMirrorBloc>().add(const PracticeStarted()),
      ),
    ],
  );
}

class _MeasuringPanel extends StatelessWidget {
  const _MeasuringPanel(this.state);

  final PracticeMirrorState state;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          ExcludeSemantics(
            child: Text(
              state.isSmiling ? '😄' : '🙂',
              style: const TextStyle(fontSize: 32),
            ),
          ),
          const SizedBox(width: FMSpacing.sm),
          Expanded(
            child: Text(
              state.isSmiling ? '좋아요, 그 미소 그대로!' : '입꼬리를 살짝 올려보세요',
              style: FMTypography.authorName.copyWith(color: Colors.white),
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: () =>
                context.read<PracticeMirrorBloc>().add(const PracticeStopped()),
            icon: const Icon(Icons.stop),
            label: const Text('종료', semanticsLabel: '측정 종료'),
          ),
        ],
      ),
      const SizedBox(height: FMSpacing.sm),
      LinearProgressIndicator(
        value: state.smileScore.clamp(0, 1),
        color: state.isSmiling ? Colors.greenAccent : Colors.white60,
        backgroundColor: Colors.white24,
        semanticsLabel: '현재 미소 강도',
      ),
    ],
  );
}

class _ReportPanel extends StatelessWidget {
  const _ReportPanel(this.state);

  final PracticeMirrorState state;

  String get _message => switch (state.smileRatio) {
    >= 0.8 => '훌륭해요! 면접 내내 안정적으로 미소를 유지했어요',
    >= 0.5 => '잘하고 있어요! 미소가 흐려진 구간만 보완하면 더 좋아질 거예요',
    _ => '그래프에서 미소가 끊긴 구간을 확인하고 다시 연습해보세요',
  };

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<PracticeMirrorBloc>();
    final ratio = (state.smileRatio * 100).floor();
    final average = (state.averageScore * 100).floor();
    final threshold = (PracticeMirrorConstants.smileThreshold * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FMSpacing.md,
      children: [
        Text(
          '미소 리포트',
          style: FMTypography.headline.copyWith(color: Colors.white),
        ),
        Semantics(
          label: '시간에 따른 미소 강도 그래프',
          value: '미소 유지율 $ratio퍼센트, 평균 강도 $average퍼센트',
          child: SizedBox(
            height: 140,
            child: SmileReportChart(
              samples: state.samples,
              duration: state.measuredDuration,
            ),
          ),
        ),
        Row(
          children: [
            for (final (title, value) in [
              ('측정 시간', state.measuredDuration.minuteSecond),
              ('미소 유지율', '$ratio%'),
              ('평균 미소 강도', '$average%'),
            ])
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: FMTypography.caption.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                      Text(
                        value,
                        style: FMTypography.title.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Text(
          _message,
          style: FMTypography.feedBody.copyWith(color: Colors.white),
        ),
        Text(
          '미소 강도는 표정이 미소로 보일 가능성을 나타내요.\n'
          '기준선($threshold%) 위에 머문 시간의 비율이 미소 유지율이에요.',
          style: FMTypography.caption.copyWith(color: Colors.white60),
        ),
        Row(
          spacing: FMSpacing.sm,
          children: [
            Expanded(
              child: FMButton(
                title: '공유',
                icon: Icons.ios_share,
                style: FMButtonStyle.secondary,
                onPressed: () async {
                  final didShare = await showFMSheet<bool>(
                    context,
                    builder: (_) => SmileShareSheet(report: state),
                  );
                  if ((didShare ?? false) && !bloc.isClosed) {
                    bloc.add(const SmileReportShared());
                  }
                },
              ),
            ),
            Expanded(
              child: FMButton(
                title: '다시 연습',
                icon: Icons.replay,
                onPressed: () => bloc.add(const PracticeRetried()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
