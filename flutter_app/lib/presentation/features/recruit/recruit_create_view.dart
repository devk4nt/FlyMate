import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'recruit_form_bloc.dart';

/// 모집 글 작성·수정. 저장한 글로 닫힌다.
class RecruitCreatePage extends StatelessWidget {
  const RecruitCreatePage({super.key, required this.isEditing});

  static const _regions = [
    '서울', '경기', '인천', '부산', '대구', '광주', '대전', '울산', '세종', //
    '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주',
  ];

  /// [post]가 있으면 수정, [study]가 있으면 스터디 정보를 미리 채운다.
  static Route<RecruitPost> route({RecruitPost? post, Study? study}) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BlocProvider(
          create: (context) => RecruitFormBloc(
            post: post,
            study: study,
            recruit: context.read<RecruitRepository>(),
          ),
          child: RecruitCreatePage(isEditing: post != null),
        ),
      );

  final bool isEditing;

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.recruitCreate,
    child: BlocConsumer<RecruitFormBloc, RecruitFormState>(
      listenWhen: (previous, current) => previous.saved != current.saved,
      listener: (context, state) => Navigator.pop(context, state.saved),
      builder: (context, state) => PopScope(
        canPop: !state.hasChanges || state.saved != null,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await showConfirmDialog(
            context,
            title: '작성을 그만둘까요?',
            message: '입력한 내용은 저장되지 않아요.',
            confirmTitle: '그만두기',
            cancelTitle: '계속 작성',
            isDestructive: true,
          )) {
            navigator.pop();
          }
        },
        child: _form(context, state),
      ),
    ),
  );

  Widget _form(BuildContext context, RecruitFormState state) {
    final bloc = context.read<RecruitFormBloc>();
    void change(RecruitFormState Function(RecruitFormState) apply) =>
        bloc.add(RecruitFormChanged(apply));

    return FMFormScaffold(
      title: isEditing ? '모집 글 수정' : '스터디원 모집',
      bottom: FMButton(
        title: isEditing ? '수정 완료' : '등록하기',
        isLoading: state.isSubmitting,
        onPressed: state.isValid
            ? () => bloc.add(const RecruitFormSubmitted())
            : null,
      ),
      children: [
        FMFormCard(
          title: '기본 정보',
          children: [
            FMTextField(
              title: '스터디 제목',
              placeholder: '예: 국내 항공사 영상면접 스터디원 모집',
              initialValue: state.title,
              maxLength: AppConstants.maxRecruitTitleLength,
              onChanged: (value) => change((s) => s.copyWith(title: value)),
            ),
            _Dropdown(
              title: '분야',
              value: state.field,
              items: {
                for (final field in RecruitField.values)
                  field: field.displayText,
              },
              onChanged: (field) => change((s) => s.copyWith(field: field)),
            ),
            FMTextField(
              title: '스터디 소개',
              placeholder: '어떤 목표로 활동하는 스터디인지 알려주세요',
              initialValue: state.description,
              minLines: 5,
              maxLines: 12,
              maxLength: AppConstants.maxRecruitDescriptionLength,
              onChanged: (value) =>
                  change((s) => s.copyWith(description: value)),
            ),
          ],
        ),
        FMFormCard(
          title: '진행 방식',
          children: [
            SegmentedButton<RecruitMeetingType>(
              showSelectedIcon: false,
              segments: [
                for (final type in RecruitMeetingType.values)
                  ButtonSegment(value: type, label: Text(type.displayText)),
              ],
              selected: {state.meetingType},
              onSelectionChanged: (selection) =>
                  change((s) => s.copyWith(meetingType: selection.first)),
            ),
            if (state.meetingType.requiresRegion)
              _Dropdown(
                title: '활동 지역',
                value: state.region,
                items: {for (final region in _regions) region: region},
                onChanged: (region) =>
                    change((s) => s.copyWith(region: region)),
              ),
          ],
        ),
        FMFormCard(
          title: '일정',
          children: [
            FMTextField(
              title: '활동 일정 (요일·시간·주기)',
              placeholder: '예: 매주 화·목 20시, 주 2회',
              initialValue: state.schedule,
              onChanged: (value) => change((s) => s.copyWith(schedule: value)),
            ),
            DateRow(
              title: '시작 예정일',
              date: state.startDate,
              onChanged: (date) => change((s) => s.copyWith(startDate: date)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('종료 예정일 설정', style: FMTypography.feedBody),
              value: state.endDate != null,
              onChanged: (isOn) => change(
                (s) => s.copyWith(
                  endDate: () =>
                      isOn ? s.startDate.add(const Duration(days: 28)) : null,
                ),
              ),
            ),
            if (state.endDate case final endDate?)
              DateRow(
                title: '종료 예정일',
                date: endDate,
                firstDate: state.startDate,
                onChanged: (date) =>
                    change((s) => s.copyWith(endDate: () => date)),
              ),
          ],
        ),
        FMFormCard(
          title: '모집 조건',
          children: [
            FMStepper(
              title: '모집 인원',
              value: state.maxMembers,
              min: 1,
              max: AppConstants.maxRecruitMembers,
              onChanged: (value) =>
                  change((s) => s.copyWith(maxMembers: value)),
            ),
            DateRow(
              title: '모집 마감일',
              date: state.deadline,
              onChanged: (date) => change((s) => s.copyWith(deadline: date)),
            ),
            if (!state.isDateOrderValid)
              Text(
                state.deadline.isAfter(state.startDate)
                    ? '마감일은 시작 예정일보다 이전이어야 해요.'
                    : '종료 예정일은 시작 예정일 이후여야 해요.',
                style: FMTypography.caption.copyWith(
                  color: context.colors.destructive,
                ),
              ),
            FMTextField(
              title: '참여 조건',
              placeholder: '예: 승무원 준비 6개월 이상, 주 1회 영상 업로드 가능',
              initialValue: state.requirement,
              onChanged: (value) =>
                  change((s) => s.copyWith(requirement: value)),
            ),
          ],
        ),
        FMFormCard(
          title: '참여 방법',
          children: [
            FMTextField(
              title: '참여·문의 방법',
              placeholder: '예: 댓글로 문의해주세요',
              initialValue: state.contactMethod,
              onChanged: (value) =>
                  change((s) => s.copyWith(contactMethod: value)),
            ),
            FMTextField(
              title: '오픈채팅 링크 (선택)',
              placeholder: 'https://open.kakao.com/...',
              initialValue: state.link,
              keyboardType: TextInputType.url,
              errorMessage: state.isLinkValid
                  ? null
                  : 'http(s)로 시작하는 링크만 등록할 수 있어요',
              onChanged: (value) => change((s) => s.copyWith(link: value)),
            ),
          ],
        ),
        Row(
          children: [
            Icon(
              Icons.privacy_tip_outlined,
              size: 18,
              color: context.colors.secondaryLabel,
            ),
            const SizedBox(width: FMSpacing.xs),
            Expanded(
              child: Text(
                '전화번호, 이메일 등 개인정보는 본문에 적지 말아주세요.',
                style: FMTypography.caption.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ),
          ],
        ),
        if (state.error case final error?) FMErrorCard(error.message),
      ],
    );
  }
}

class _Dropdown<T extends Object> extends StatelessWidget {
  const _Dropdown({
    required this.title,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String title;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: title),
    hint: const Text('선택해주세요'),
    items: [
      for (final MapEntry(:key, :value) in items.entries)
        DropdownMenuItem(value: key, child: Text(value)),
    ],
    onChanged: (value) {
      if (value != null) onChanged(value);
    },
  );
}

/// 날짜를 보여주고 탭하면 달력을 연다.
class DateRow extends StatelessWidget {
  const DateRow({
    super.key,
    required this.title,
    required this.date,
    required this.onChanged,
    this.firstDate,
  });

  final String title;
  final DateTime date;
  final DateTime? firstDate;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title, style: FMTypography.feedBody),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: FMSpacing.xs,
      children: [
        Text(date.koreanFormatted, style: FMTypography.authorName),
        const Icon(Icons.calendar_month, size: 20),
      ],
    ),
    onTap: () async {
      final now = DateTime.now();
      final initial = date.toLocal();
      // 이미 지난 날짜가 저장된 글도 수정할 수 있어야 한다
      final first =
          firstDate?.toLocal() ?? (initial.isBefore(now) ? initial : now);
      final picked = await showDatePicker(
        context: context,
        initialDate: initial.isBefore(first) ? first : initial,
        firstDate: first,
        lastDate: DateTime(now.year + 5),
      );
      if (picked == null) return;
      // 시각은 유지한다 — 자정으로 바꾸면 오늘 마감이 즉시 지난 것이 된다
      onChanged(
        picked.copyWith(
          hour: initial.hour,
          minute: initial.minute,
          second: initial.second,
        ),
      );
    },
  );
}
