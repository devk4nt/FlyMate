import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/app_constants.dart';
import '../../services/analytics.dart';
import '../../services/notifications_service.dart';

sealed class PracticeMirrorEvent {
  const PracticeMirrorEvent();
}

/// 얼굴 분석 결과. 얼굴이 없으면 [score]가 null이다.
final class FaceAnalyzed extends PracticeMirrorEvent {
  const FaceAnalyzed(this.score);
  final double? score;
}

final class PracticeStarted extends PracticeMirrorEvent {
  const PracticeStarted();
}

final class PracticeStopped extends PracticeMirrorEvent {
  const PracticeStopped();
}

final class PracticeRetried extends PracticeMirrorEvent {
  const PracticeRetried();
}

final class MirrorToggled extends PracticeMirrorEvent {
  const MirrorToggled();
}

final class SmileReportShared extends PracticeMirrorEvent {
  const SmileReportShared();
}

enum PracticePhase { ready, measuring, finished }

class PracticeMirrorState extends Equatable {
  const PracticeMirrorState({
    this.phase = PracticePhase.ready,
    this.smileScore = 0,
    this.samples = const [],
    this.startedAt,
    this.isMirrored = false,
    this.showsShortSessionNotice = false,
    this.hasStarted = false,
    this.requestsReview = false,
  });

  final PracticePhase phase;

  /// 현재 미소 강도 (0~1)
  final double smileScore;

  /// 측정 중 [PracticeMirrorConstants.sampleInterval] 간격으로 쌓은 미소 강도
  final List<double> samples;
  final DateTime? startedAt;

  /// 기본은 면접관이 보는 시점(비반전), 켜면 거울처럼 좌우를 뒤집는다.
  final bool isMirrored;

  /// 최소 시간을 못 채워 리포트 없이 돌아왔는지
  final bool showsShortSessionNotice;
  final bool hasStarted;

  /// 앱 평가를 요청할 시점
  final bool requestsReview;

  bool get isSmiling => smileScore >= PracticeMirrorConstants.smileThreshold;

  double get smileRatio => samples.isEmpty
      ? 0
      : samples
                .where((s) => s >= PracticeMirrorConstants.smileThreshold)
                .length /
            samples.length;

  double get averageScore =>
      samples.isEmpty ? 0 : samples.reduce((a, b) => a + b) / samples.length;

  /// 벽시계가 아닌 샘플 누적 기준 — 얼굴이 보이지 않는 동안은 멈춘다.
  Duration get measuredDuration =>
      PracticeMirrorConstants.sampleInterval * samples.length;

  PracticeMirrorState copyWith({
    PracticePhase? phase,
    double? smileScore,
    List<double>? samples,
    DateTime? Function()? startedAt,
    bool? isMirrored,
    bool? showsShortSessionNotice,
    bool? hasStarted,
    bool? requestsReview,
  }) => PracticeMirrorState(
    phase: phase ?? this.phase,
    smileScore: smileScore ?? this.smileScore,
    samples: samples ?? this.samples,
    startedAt: startedAt == null ? this.startedAt : startedAt(),
    isMirrored: isMirrored ?? this.isMirrored,
    showsShortSessionNotice:
        showsShortSessionNotice ?? this.showsShortSessionNotice,
    hasStarted: hasStarted ?? this.hasStarted,
    requestsReview: requestsReview ?? this.requestsReview,
  );

  @override
  List<Object?> get props => [
    phase,
    smileScore,
    samples,
    startedAt,
    isMirrored,
    showsShortSessionNotice,
    hasStarted,
    requestsReview,
  ];
}

class PracticeMirrorBloc
    extends Bloc<PracticeMirrorEvent, PracticeMirrorState> {
  PracticeMirrorBloc({
    required this._preferences,
    required this._notifications,
    required this._analytics,
    this._now = DateTime.now,
  }) : super(const PracticeMirrorState()) {
    on<FaceAnalyzed>(_onFaceAnalyzed);
    on<PracticeStarted>((_, emit) {
      _analytics.track(AnalyticsEvents.smilePracticeStarted);
      _lastFaceAt = null;
      emit(
        state.copyWith(
          phase: PracticePhase.measuring,
          samples: const [],
          startedAt: _now,
          showsShortSessionNotice: false,
          hasStarted: true,
        ),
      );
    });
    on<PracticeStopped>(_onStopped);
    on<PracticeRetried>(
      (_, emit) => emit(
        state.copyWith(
          phase: PracticePhase.ready,
          samples: const [],
          startedAt: () => null,
        ),
      ),
    );
    on<MirrorToggled>(
      (_, emit) => emit(state.copyWith(isMirrored: !state.isMirrored)),
    );
    on<SmileReportShared>(
      (_, _) => _analytics.track(AnalyticsEvents.smileReportShared, {
        'smile_ratio_percent': '${(state.smileRatio * 100).floor()}',
      }),
    );
  }

  /// 분석이 이보다 오래 비면 얼굴이 사라졌던 것으로 보고 그 구간은 세지 않는다.
  static const _maximumGap = Duration(milliseconds: 500);

  final SharedPreferencesAsync _preferences;
  final LocalNotifications _notifications;
  final Analytics _analytics;
  final DateTime Function() _now;

  /// 지금까지 쌓은 샘플이 나타내는 마지막 시각
  DateTime? _lastFaceAt;

  void _onFaceAnalyzed(FaceAnalyzed event, Emitter<PracticeMirrorState> emit) {
    if (state.phase == PracticePhase.finished) return;
    final score = event.score;
    if (score == null) {
      _lastFaceAt = null;
      emit(state.copyWith(smileScore: 0));
      return;
    }
    if (state.phase != PracticePhase.measuring) {
      emit(state.copyWith(smileScore: score));
      return;
    }
    final now = _now();
    final last = _lastFaceAt;
    if (last == null || now.difference(last) > _maximumGap) {
      _lastFaceAt = now;
      emit(
        state.copyWith(smileScore: score, samples: [...state.samples, score]),
      );
      return;
    }
    // 기기마다 분석 속도가 다르므로 프레임 수가 아니라 흐른 시간만큼 샘플을 쌓는다
    const interval = PracticeMirrorConstants.sampleInterval;
    final count =
        now.difference(last).inMilliseconds ~/ interval.inMilliseconds;
    _lastFaceAt = last.add(interval * count);
    emit(
      state.copyWith(
        smileScore: score,
        samples: count == 0
            ? null
            : [...state.samples, for (var i = 0; i < count; i++) score],
      ),
    );
  }

  Future<void> _onStopped(
    PracticeStopped event,
    Emitter<PracticeMirrorState> emit,
  ) async {
    if (state.phase != PracticePhase.measuring) return;
    if (state.measuredDuration <
        PracticeMirrorConstants.minimumReportDuration) {
      emit(
        state.copyWith(
          phase: PracticePhase.ready,
          samples: const [],
          startedAt: () => null,
          showsShortSessionNotice: true,
        ),
      );
      return;
    }
    emit(state.copyWith(phase: PracticePhase.finished));
    final ratio = state.smileRatio;
    final percent = (ratio * 100).floor();
    _analytics.track(AnalyticsEvents.smileReportShown, {
      'smile_ratio_percent': '$percent',
      'duration_seconds': '${state.measuredDuration.inSeconds}',
    });

    final completed =
        (await _preferences.getInt(PreferenceKeys.completedReportCount) ?? 0) +
        1;
    await _preferences.setInt(PreferenceKeys.completedReportCount, completed);
    // 1일 1미소 알림 문구에 쓴다 (기기 안에만 저장)
    await _preferences.setInt(
      PreferenceKeys.recentSmileRatioPercentPlusOne,
      percent + 1,
    );
    if (await _preferences.getBool(PreferenceKeys.reminderEnabled) ?? false) {
      final stored =
          await _preferences.getInt(PreferenceKeys.reminderMinutesPlusOne) ?? 0;
      await _notifications.rescheduleSmileReminders(
        minutesFromMidnight: stored > 0
            ? stored - 1
            : PracticeMirrorConstants.reminderDefaultMinutes,
        recentSmileRatioPercent: percent,
      );
    }

    if (completed < PracticeMirrorConstants.reviewMinCompletedReports ||
        ratio < PracticeMirrorConstants.reviewMinSmileRatio) {
      return;
    }
    await Future<void>.delayed(PracticeMirrorConstants.reviewPromptDelay);
    if (!emit.isDone) emit(state.copyWith(requestsReview: true));
  }

  @override
  Future<void> close() {
    if (!state.hasStarted) {
      _analytics.track(AnalyticsEvents.smilePracticeAbandoned);
    }
    return super.close();
  }
}
