import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/recruit.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'study_form_cubits.dart';

/// 초대 코드로 스터디 가입을 신청한다. 신청을 보냈으면 true로 닫힌다.
class JoinStudyPage extends StatefulWidget {
  const JoinStudyPage({super.key, this.inviteCode = ''});

  final String inviteCode;

  static Route<bool> route({String inviteCode = ''}) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BlocProvider(
      create: (context) => JoinStudyCubit(
        studies: context.read<StudyRepository>(),
        analytics: context.read<Analytics>(),
      ),
      child: JoinStudyPage(inviteCode: inviteCode),
    ),
  );

  @override
  State<JoinStudyPage> createState() => _JoinStudyPageState();
}

class _JoinStudyPageState extends State<JoinStudyPage> {
  late var _code = widget.inviteCode;

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.joinStudy,
    child: BlocBuilder<JoinStudyCubit, LoadingState<JoinRequest>>(
      builder: (context, state) {
        final cubit = context.read<JoinStudyCubit>();
        final isSent = state is Loaded<JoinRequest>;
        return PopScope(
          canPop: !isSent,
          onPopInvokedWithResult: (didPop, _) {
            // 시스템 뒤로가기로 닫아도 신청 성공을 알려 목록을 갱신하게 한다
            if (!didPop) Navigator.pop(context, true);
          },
          child: FMFormScaffold(
            title: '스터디 참여',
            bottom: FMButton(
              title: isSent ? '확인' : '참여 요청',
              isLoading: state.isLoading,
              onPressed: isSent
                  ? () => Navigator.pop(context, true)
                  : _code.isValidInviteCode
                  ? () => cubit.submit(_code)
                  : null,
            ),
            children: isSent
                ? const [
                    FMCard(
                      child: FMEmptyState(
                        icon: Icons.send,
                        title: '참여 요청이 전송되었습니다',
                        description: '스터디 팀장이 승인하면 참여할 수 있습니다.',
                      ),
                    ),
                  ]
                : [
                    const FMIntroHeader(
                      icon: Icons.person_add,
                      title: '팀과 함께 시작해요',
                      description: '스터디 팀장이 공유한 초대 코드가 필요해요.',
                    ),
                    FMFormCard(
                      title: '초대 코드',
                      children: [
                        FMTextField(
                          title: '6자리 코드',
                          placeholder: '6자리 코드 입력',
                          initialValue: _code,
                          maxLength: AppConstants.inviteCodeLength,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [_UpperCaseFormatter()],
                          errorMessage: switch (state) {
                            Failed<JoinRequest>(:final error) => error.message,
                            _ => null,
                          },
                          onChanged: (value) {
                            cubit.codeEdited();
                            setState(() => _code = value);
                          },
                        ),
                      ],
                    ),
                  ],
          ),
        );
      },
    ),
  );
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// 스터디를 만든다. 성공하면 생성된 [Study]로 닫힌다.
class StudyCreatePage extends StatefulWidget {
  const StudyCreatePage({super.key, this.recruitPost});

  /// 모집 글에서 진입하면 글 내용을 미리 채운다.
  final RecruitPost? recruitPost;

  static Route<Study> route({RecruitPost? recruitPost}) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BlocProvider(
      create: (context) => StudyCreateCubit(context.read<StudyRepository>()),
      child: StudyCreatePage(recruitPost: recruitPost),
    ),
  );

  @override
  State<StudyCreatePage> createState() => _StudyCreatePageState();
}

class _StudyCreatePageState extends State<StudyCreatePage> {
  static const _minMembers = 2;

  late var _name =
      widget.recruitPost?.title.characters
          .take(AppConstants.maxStudyNameLength)
          .toString() ??
      '';
  late var _description = widget.recruitPost?.description ?? '';
  late var _maxMembers =
      widget.recruitPost?.maxMembers.clamp(
        _minMembers,
        AppConstants.maxStudyMembers,
      ) ??
      AppConstants.maxStudyMembers;

  bool get _isValid => !_name.isBlank && !_description.isBlank;

  @override
  Widget build(BuildContext context) {
    final isPrefilled = widget.recruitPost != null;
    return TrackedScreen(
      name: Screens.studyCreate,
      child: BlocConsumer<StudyCreateCubit, LoadingState<Study>>(
        listener: (context, state) {
          switch (state) {
            case Loaded<Study>(:final value):
              Navigator.pop(context, value);
            case Failed<Study>(:final error):
              showToast(context, error.message, type: ToastType.error);
            default:
              break;
          }
        },
        builder: (context, state) => FMFormScaffold(
          title: '스터디 만들기',
          bottom: FMButton(
            title: '스터디 만들기',
            isLoading: state.isLoading,
            onPressed: _isValid
                ? () => context.read<StudyCreateCubit>().submit(
                    name: _name,
                    description: _description,
                    maxMembers: _maxMembers,
                  )
                : null,
          ),
          children: [
            FMIntroHeader(
              icon: Icons.groups,
              title: isPrefilled ? '스터디방을 열어 참여자를 맞이하세요' : '새로운 팀을 시작해요',
              description: isPrefilled
                  ? '모집 글 정보를 미리 채웠어요. 확인 후 바로 시작할 수 있어요.'
                  : '영상을 공유하고 피드백과 알림을 한곳에서 관리하세요.',
            ),
            FMFormCard(
              title: '스터디 정보',
              step: '01',
              children: [
                FMTextField(
                  title: '스터디 이름',
                  placeholder: '예: 항공사 면접 스피치 스터디',
                  initialValue: _name,
                  maxLength: AppConstants.maxStudyNameLength,
                  onChanged: (value) => setState(() => _name = value),
                ),
                FMTextField(
                  title: '스터디 소개',
                  placeholder: '어떤 목표로 활동하는 스터디인지 알려주세요',
                  initialValue: _description,
                  minLines: 4,
                  maxLines: 8,
                  onChanged: (value) => setState(() => _description = value),
                ),
              ],
            ),
            FMFormCard(
              title: '함께할 인원',
              step: '02',
              children: [
                FMStepper(
                  title: '최대 인원',
                  description: '운영자를 포함한 전체 인원이에요',
                  value: _maxMembers,
                  min: _minMembers,
                  max: AppConstants.maxStudyMembers,
                  onChanged: (value) => setState(() => _maxMembers = value),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
