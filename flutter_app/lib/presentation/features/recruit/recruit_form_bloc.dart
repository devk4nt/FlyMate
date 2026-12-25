import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';

class RecruitFormState extends Equatable {
  const RecruitFormState({
    this.title = '',
    this.description = '',
    this.field,
    this.meetingType = RecruitMeetingType.online,
    this.region,
    this.schedule = '',
    required this.startDate,
    this.endDate,
    this.maxMembers = 4,
    required this.deadline,
    this.requirement = '',
    this.contactMethod = '',
    this.link = '',
    this.hasChanges = false,
    this.isSubmitting = false,
    this.error,
    this.saved,
  });

  factory RecruitFormState.initial({
    RecruitPost? post,
    Study? study,
    required DateTime now,
  }) {
    if (post != null) {
      return RecruitFormState(
        title: post.title,
        description: post.description,
        field: post.field,
        meetingType: post.meetingType,
        region: post.region,
        schedule: post.schedule,
        startDate: post.startDate,
        endDate: post.endDate,
        maxMembers: post.maxMembers,
        deadline: post.deadline,
        requirement: post.requirement,
        contactMethod: post.contactMethod,
        link: post.linkUrl ?? '',
      );
    }
    final nextWeek = now.add(const Duration(days: 7));
    return RecruitFormState(
      title: study?.name ?? '',
      description: study?.description ?? '',
      maxMembers:
          study?.maxMembers.clamp(1, AppConstants.maxRecruitMembers) ?? 4,
      startDate: nextWeek,
      deadline: nextWeek,
    );
  }

  final String title;
  final String description;
  final RecruitField? field;
  final RecruitMeetingType meetingType;
  final String? region;
  final String schedule;
  final DateTime startDate;

  /// 종료 예정일 (정하지 않았으면 null)
  final DateTime? endDate;
  final int maxMembers;
  final DateTime deadline;
  final String requirement;
  final String contactMethod;
  final String link;
  final bool hasChanges;
  final bool isSubmitting;
  final AppError? error;
  final RecruitPost? saved;

  bool get isLinkValid {
    if (link.isBlank) return true;
    final uri = Uri.tryParse(link.trim());
    return uri != null &&
        (uri.isScheme('http') || uri.isScheme('https')) &&
        uri.host.isNotEmpty;
  }

  bool get isDateOrderValid =>
      !deadline.isAfter(startDate) &&
      (endDate == null || !endDate!.isBefore(startDate));

  bool get isValid =>
      !title.isBlank &&
      !description.isBlank &&
      field != null &&
      !schedule.isBlank &&
      !requirement.isBlank &&
      !contactMethod.isBlank &&
      (!meetingType.requiresRegion || region != null) &&
      isDateOrderValid &&
      isLinkValid;

  RecruitFormState copyWith({
    String? title,
    String? description,
    RecruitField? field,
    RecruitMeetingType? meetingType,
    String? region,
    String? schedule,
    DateTime? startDate,
    DateTime? Function()? endDate,
    int? maxMembers,
    DateTime? deadline,
    String? requirement,
    String? contactMethod,
    String? link,
    bool? hasChanges,
    bool? isSubmitting,
    AppError? Function()? error,
    RecruitPost? saved,
  }) => RecruitFormState(
    title: title ?? this.title,
    description: description ?? this.description,
    field: field ?? this.field,
    meetingType: meetingType ?? this.meetingType,
    region: region ?? this.region,
    schedule: schedule ?? this.schedule,
    startDate: startDate ?? this.startDate,
    endDate: endDate == null ? this.endDate : endDate(),
    maxMembers: maxMembers ?? this.maxMembers,
    deadline: deadline ?? this.deadline,
    requirement: requirement ?? this.requirement,
    contactMethod: contactMethod ?? this.contactMethod,
    link: link ?? this.link,
    hasChanges: hasChanges ?? this.hasChanges,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    error: error == null ? this.error : error(),
    saved: saved ?? this.saved,
  );

  @override
  List<Object?> get props => [
    title,
    description,
    field,
    meetingType,
    region,
    schedule,
    startDate,
    endDate,
    maxMembers,
    deadline,
    requirement,
    contactMethod,
    link,
    hasChanges,
    isSubmitting,
    error,
    saved,
  ];
}

sealed class RecruitFormEvent {
  const RecruitFormEvent();
}

/// 입력이 바뀌었다. 전달한 값만 갱신한다.
final class RecruitFormChanged extends RecruitFormEvent {
  const RecruitFormChanged(this.apply);
  final RecruitFormState Function(RecruitFormState state) apply;
}

final class RecruitFormSubmitted extends RecruitFormEvent {
  const RecruitFormSubmitted();
}

class RecruitFormBloc extends Bloc<RecruitFormEvent, RecruitFormState> {
  RecruitFormBloc({
    this._post,
    Study? study,
    required this._recruit,
    DateTime Function() now = DateTime.now,
  }) : super(RecruitFormState.initial(post: _post, study: study, now: now())) {
    on<RecruitFormChanged>(
      (event, emit) => emit(event.apply(state).copyWith(hasChanges: true)),
    );
    on<RecruitFormSubmitted>(_onSubmitted);
  }

  /// 수정할 글. 없으면 새 글을 쓴다.
  final RecruitPost? _post;
  final RecruitRepository _recruit;

  Future<void> _onSubmitted(
    RecruitFormSubmitted event,
    Emitter<RecruitFormState> emit,
  ) async {
    final field = state.field;
    if (!state.isValid || state.isSubmitting || field == null) return;
    emit(state.copyWith(isSubmitting: true, error: () => null));
    final draft = RecruitPostDraft(
      title: state.title,
      description: state.description,
      field: field,
      meetingType: state.meetingType,
      region: state.meetingType.requiresRegion ? state.region : null,
      schedule: state.schedule,
      startDate: state.startDate,
      endDate: state.endDate,
      maxMembers: state.maxMembers,
      deadline: state.deadline,
      requirement: state.requirement,
      contactMethod: state.contactMethod,
      linkUrl: state.link.nonBlankOrNull,
    );
    try {
      final saved = _post == null
          ? await _recruit.createPost(draft)
          : await _recruit.updatePost(_post.id, draft);
      emit(state.copyWith(isSubmitting: false, saved: saved));
    } catch (e) {
      emit(state.copyWith(isSubmitting: false, error: () => AppError.from(e)));
    }
  }
}
