import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

class ProfileEditState extends Equatable {
  const ProfileEditState({
    required this.original,
    required this.name,
    this.image,
    this.isSaving = false,
    this.error,
    this.saved,
  });

  final User original;
  final String name;
  final Uint8List? image;
  final bool isSaving;
  final AppError? error;
  final User? saved;

  bool get canSave =>
      !name.isBlank && (name.trim() != original.name || image != null);

  ProfileEditState copyWith({
    String? name,
    Uint8List? image,
    bool? isSaving,
    AppError? Function()? error,
    User? saved,
  }) => ProfileEditState(
    original: original,
    name: name ?? this.name,
    image: image ?? this.image,
    isSaving: isSaving ?? this.isSaving,
    error: error == null ? this.error : error(),
    saved: saved ?? this.saved,
  );

  @override
  List<Object?> get props => [original, name, image, isSaving, error, saved];
}

class ProfileEditCubit extends Cubit<ProfileEditState> {
  ProfileEditCubit(User user, this._users)
    : super(ProfileEditState(original: user, name: user.name));

  final UserRepository _users;

  void changeName(String name) => emit(state.copyWith(name: name));

  void selectImage(Uint8List image) => emit(state.copyWith(image: image));

  Future<void> save() async {
    if (!state.canSave || state.isSaving) return;
    emit(state.copyWith(isSaving: true, error: () => null));
    try {
      final user = await _users.updateProfile(
        name: state.name.trim(),
        profileImage: state.image,
      );
      if (!isClosed) emit(state.copyWith(isSaving: false, saved: user));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isSaving: false, error: () => AppError.from(e)));
    }
  }
}

/// 프로필 수정. 가입 직후 임시 이름을 바꾸는 이름 설정 화면으로도 쓴다.
class ProfileEditPage extends StatelessWidget {
  const ProfileEditPage({super.key, required this.isNameSetup});

  static Route<void> route({bool isNameSetup = false}) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ProfileEditPage(isNameSetup: isNameSetup),
  );

  final bool isNameSetup;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) => ProfileEditCubit(
      context.read<SessionCubit>().state!,
      context.read<UserRepository>(),
    ),
    child: TrackedScreen(
      name: Screens.profileEdit,
      child: BlocConsumer<ProfileEditCubit, ProfileEditState>(
        listener: (context, state) {
          if (state.saved case final user?) {
            context.read<SessionCubit>().update(user);
            Navigator.pop(context);
          } else if (state.error ==
              const BusinessError(BusinessErrorType.nameAlreadyTaken)) {
            showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('이름 중복'),
                content: Text(state.error!.message),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('확인'),
                  ),
                ],
              ),
            );
          }
        },
        listenWhen: (previous, current) =>
            previous.saved != current.saved || previous.error != current.error,
        builder: (context, state) {
          final cubit = context.read<ProfileEditCubit>();
          return FMFormScaffold(
            title: isNameSetup ? '이름 설정' : '프로필 수정',
            actions: [
              if (isNameSetup)
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('나중에'),
                ),
            ],
            bottom: FMButton(
              title: '변경사항 저장',
              isLoading: state.isSaving,
              onPressed: state.canSave ? cubit.save : null,
            ),
            children: [
              if (isNameSetup)
                const FMIntroHeader(
                  icon: Icons.waving_hand,
                  title: '어떻게 불러드릴까요?',
                  description: '피드백을 주고받을 때 상대에게 이 이름으로 보여요. 실명이 아니어도 괜찮아요.',
                ),
              _PhotoCard(state),
              FMFormCard(
                title: '이름',
                children: [
                  FMTextField(
                    title: '이름',
                    placeholder: '이름을 입력하세요',
                    initialValue: state.original.name,
                    maxLength: AppConstants.maxUserNameLength,
                    onChanged: cubit.changeName,
                  ),
                ],
              ),
              if (state.error case final error?) FMErrorCard(error.message),
            ],
          );
        },
      ),
    ),
  );
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard(this.state);

  final ProfileEditState state;

  @override
  Widget build(BuildContext context) => FMCard(
    child: Column(
      children: [
        if (state.image case final image?)
          CircleAvatar(radius: 48, backgroundImage: MemoryImage(image))
        else
          FMProfileImage(
            url: state.original.profileImageUrl,
            name: state.original.name,
            size: 96,
          ),
        TextButton.icon(
          onPressed: () => _pick(context),
          icon: const Icon(Icons.photo_library),
          label: const Text('사진 변경'),
        ),
      ],
    ),
  );

  Future<void> _pick(BuildContext context) async {
    final cubit = context.read<ProfileEditCubit>();
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: AppConstants.profileImageMaxDimension,
        maxHeight: AppConstants.profileImageMaxDimension,
        imageQuality: AppConstants.profileImageQuality,
        // 위치 같은 메타데이터는 프로필 사진에 필요 없다
        requestFullMetadata: false,
      );
      if (file != null) cubit.selectImage(await file.readAsBytes());
    } catch (e) {
      if (context.mounted) {
        showToast(context, AppError.from(e).message, type: ToastType.error);
      }
    }
  }
}
