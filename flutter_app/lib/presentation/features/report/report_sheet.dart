import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/report.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

enum ReportResult { submitted, alreadyReported }

/// 신고 시트를 열고 결과를 돌려준다. 취소하면 null.
Future<ReportResult?> showReportSheet(
  BuildContext context, {
  required ReportTargetType type,
  required String targetId,
}) => showFMSheet<ReportResult>(
  context,
  builder: (_) => BlocProvider(
    create: (context) => ReportCubit(
      type: type,
      targetId: targetId,
      reports: context.read<ReportRepository>(),
    )..checkAlreadyReported(),
    child: TrackedScreen(name: Screens.report, child: _ReportSheet(type)),
  ),
);

/// 신고 시트를 열고 결과를 토스트로 알린다.
Future<ReportResult?> reportContent(
  BuildContext context, {
  required ReportTargetType type,
  required String targetId,
  String alreadyReportedMessage = '이미 신고한 항목입니다',
}) async {
  final result = await showReportSheet(context, type: type, targetId: targetId);
  if (!context.mounted) return result;
  switch (result) {
    case ReportResult.submitted:
      showToast(context, '신고가 접수되었습니다', type: ToastType.success);
    case ReportResult.alreadyReported:
      showToast(context, alreadyReportedMessage);
    case null:
  }
  return result;
}

/// 차단 확인 창. 영상·피드백 화면이 같은 문구를 쓴다.
Future<bool> confirmBlock(
  BuildContext context, {
  required String name,
  String message = '차단한 사용자의 영상과 피드백이 더 이상 보이지 않아요. 설정 > 차단한 사용자에서 해제할 수 있어요.',
}) => showConfirmDialog(
  context,
  title: '$name님을 차단할까요?',
  message: message,
  confirmTitle: '차단하기',
  isDestructive: true,
);

class ReportState extends Equatable {
  const ReportState({
    this.reason,
    this.detail = '',
    this.isSubmitting = false,
    this.error,
    this.result,
  });

  final ReportReason? reason;
  final String detail;
  final bool isSubmitting;
  final AppError? error;
  final ReportResult? result;

  ReportState copyWith({
    ReportReason? reason,
    String? detail,
    bool? isSubmitting,
    AppError? Function()? error,
    ReportResult? result,
  }) => ReportState(
    reason: reason ?? this.reason,
    detail: detail ?? this.detail,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    error: error == null ? this.error : error(),
    result: result ?? this.result,
  );

  @override
  List<Object?> get props => [reason, detail, isSubmitting, error, result];
}

class ReportCubit extends Cubit<ReportState> {
  ReportCubit({
    required this._type,
    required this._targetId,
    required this._reports,
  }) : super(const ReportState());

  final ReportTargetType _type;
  final String _targetId;
  final ReportRepository _reports;

  Future<void> checkAlreadyReported() async {
    try {
      final isReported = await _reports.checkAlreadyReported(_type, _targetId);
      if (isReported && !isClosed) {
        emit(state.copyWith(result: ReportResult.alreadyReported));
      }
    } catch (_) {
      // 확인에 실패해도 신고는 할 수 있다 — 중복이면 서버가 거부한다
    }
  }

  void selectReason(ReportReason reason) =>
      emit(state.copyWith(reason: reason));

  void changeDetail(String detail) => emit(state.copyWith(detail: detail));

  Future<void> submit() async {
    final reason = state.reason;
    if (reason == null || state.isSubmitting) return;
    emit(state.copyWith(isSubmitting: true, error: () => null));
    try {
      await _reports.createReport(
        targetType: _type,
        targetId: _targetId,
        reason: reason,
        detail: state.detail.nonBlankOrNull,
      );
      if (isClosed) return;
      emit(state.copyWith(isSubmitting: false, result: ReportResult.submitted));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isSubmitting: false, error: () => AppError.from(e)));
    }
  }
}

class _ReportSheet extends StatelessWidget {
  const _ReportSheet(this.type);

  final ReportTargetType type;

  String get _title => switch (type) {
    ReportTargetType.feedback => '피드백 신고',
    ReportTargetType.user => '사용자 신고',
    ReportTargetType.recruitPost => '모집 글 신고',
    ReportTargetType.recruitComment => '댓글 신고',
    ReportTargetType.quickFeedbackRequest => '빠른 피드백 영상 신고',
    ReportTargetType.quickFeedbackReview => '빠른 피드백 신고',
  };

  @override
  Widget build(BuildContext context) => BlocConsumer<ReportCubit, ReportState>(
    listenWhen: (previous, current) => previous.result != current.result,
    listener: (context, state) => Navigator.pop(context, state.result),
    builder: (context, state) {
      final cubit = context.read<ReportCubit>();
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          FMSpacing.lg,
          0,
          FMSpacing.lg,
          FMSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_title, style: FMTypography.title),
            const SizedBox(height: FMSpacing.xxs),
            Text(
              '신고 사유를 선택해 주세요.',
              style: FMTypography.callout.copyWith(
                color: context.colors.secondaryLabel,
              ),
            ),
            const SizedBox(height: FMSpacing.sm),
            RadioGroup<ReportReason>(
              groupValue: state.reason,
              onChanged: (reason) {
                if (reason != null) cubit.selectReason(reason);
              },
              child: Column(
                children: [
                  for (final reason in ReportReason.values)
                    RadioListTile(
                      contentPadding: EdgeInsets.zero,
                      value: reason,
                      title: Text(
                        reason.displayText,
                        style: FMTypography.feedBody,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: FMSpacing.sm),
            FMTextField(
              title: '상세 내용 (선택)',
              placeholder: '추가 설명을 입력해 주세요',
              minLines: 3,
              maxLines: 5,
              maxLength: AppConstants.maxReportDetailLength,
              onChanged: cubit.changeDetail,
            ),
            if (state.error case final error?) ...[
              const SizedBox(height: FMSpacing.sm),
              FMErrorCard(error.message),
            ],
            const SizedBox(height: FMSpacing.md),
            FMButton(
              title: '신고하기',
              style: FMButtonStyle.destructive,
              isLoading: state.isSubmitting,
              onPressed: state.reason == null ? null : cubit.submit,
            ),
          ],
        ),
      );
    },
  );
}
