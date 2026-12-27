import 'dart:async';

import 'package:app_settings/app_settings.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/app_constants.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../../services/device_services.dart';
import '../../services/notifications_service.dart';
import '../../services/push_registration.dart';
import '../../services/social_sign_in.dart';
import 'blocked_users_view.dart';
import 'my_activity_sheet.dart';
import 'profile_edit_view.dart';
import 'settings_bloc.dart';
import 'study_management_view.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.settings,
    child: BlocProvider(
      create: (context) => SettingsBloc(
        auth: context.read<AuthRepository>(),
        users: context.read<UserRepository>(),
        push: context.read<PushService>(),
        registration: context.read<PushRegistration>(),
        notifications: context.read<LocalNotifications>(),
        socialSignIn: context.read<SocialSignIn>(),
        preferences: context.read<SharedPreferencesAsync>(),
        imageCache: context.read<ImageDiskCache>(),
        analytics: context.read<Analytics>(),
      )..add(const SettingsStarted()),
      child: const _SettingsBody(),
    ),
  );
}

class _SettingsBody extends StatefulWidget {
  const _SettingsBody();

  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  late final _lifecycle = AppLifecycleListener(
    // 시스템 설정에서 알림 권한을 바꾸고 돌아온 경우를 반영한다
    onResume: () => context.read<SettingsBloc>().add(const SettingsStarted()),
  );
  late final Future<DeviceDetails> _details = DeviceDetails.load();

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const FMRootAppBar('설정'),
    body: BlocListener<SettingsBloc, SettingsState>(
      listenWhen: (previous, current) =>
          !identical(previous.permissionPrompt, current.permissionPrompt),
      listener: (context, _) => _promptPermission(context),
      child: MessageListener<SettingsBloc, SettingsState>(
        selector: (state) => state.message,
        child: BlocBuilder<SessionCubit, User?>(
          builder: (context, user) => user == null
              ? const SizedBox.shrink()
              : BlocBuilder<SettingsBloc, SettingsState>(
                  builder: (context, state) => AbsorbPointer(
                    absorbing: state.isProcessing,
                    child: _list(context, user, state),
                  ),
                ),
        ),
      ),
    ),
  );

  Widget _list(BuildContext context, User user, SettingsState state) {
    final bloc = context.read<SettingsBloc>();
    return ListView(
      padding: const EdgeInsets.all(FMSpacing.md),
      children: [
        _ProfileCard(user),
        _Section('서비스', [
          _Row(
            icon: Icons.insights,
            title: '나의 활동',
            subtitle: '올린 영상과 피드백 활동을 확인해요',
            onTap: () => showActivity(
              context,
              name: user.name,
              imageUrl: user.profileImageUrl,
            ),
          ),
          _Row(
            icon: Icons.groups,
            title: '스터디 관리',
            subtitle: '참여 중인 스터디를 관리해요',
            onTap: () => Navigator.push(context, StudyManagementPage.route()),
          ),
          _Row(
            icon: Icons.person_off,
            title: '차단한 사용자',
            subtitle: '차단한 사용자를 관리해요',
            onTap: () => Navigator.push(context, BlockedUsersPage.route()),
          ),
        ]),
        _Section('현직자 인증', [
          _Row(
            icon: Icons.verified,
            title: '현직자 인증하기',
            subtitle: '재직·합격 증명으로 현직자 뱃지를 받아요',
            onTap: () => _compose(
              context,
              subject: '[FlyMate 현직자 인증] 인증 신청',
              body: verificationMailBody(user),
            ),
          ),
        ]),
        _Section('알림', [
          _SwitchRow(
            icon: Icons.notifications,
            title: '푸시 알림',
            subtitle: '새 피드백과 스터디 소식을 받아요',
            value: state.isPushEnabled,
            onChanged: (value) => bloc.add(PushToggled(isEnabled: value)),
          ),
          _SwitchRow(
            icon: Icons.sentiment_satisfied_alt,
            title: '1일 1미소 알림',
            subtitle: '매일 정해진 시간에 미소 연습을 알려드려요',
            value: state.isReminderEnabled,
            onChanged: (value) =>
                bloc.add(SmileReminderToggled(isEnabled: value)),
          ),
          if (state.isReminderEnabled)
            _Row(
              icon: Icons.schedule,
              title: '알림 시간',
              trailing: Text(
                _reminderTime(state).format(context),
                style: FMTypography.authorName,
              ),
              onTap: () => _pickReminderTime(context, state),
            ),
        ]),
        _Section('고객 지원', [
          _Row(
            icon: Icons.star,
            title: 'FlyMate 평가하기',
            onTap: () => InAppReview.instance.openStoreListing(
              appStoreId: AppConstants.appStoreId,
            ),
          ),
          _Row(
            icon: Icons.mail,
            title: '개발자에게 문의하기',
            subtitle: '버그와 개선 의견을 이메일로 보내요',
            onTap: () => _compose(
              context,
              subject: '[FlyMate 문의] 문의 유형을 입력해 주세요',
              body: contactMailBody(user),
            ),
          ),
        ]),
        _Section('계정', [
          _Row(
            icon: Icons.logout,
            title: '로그아웃',
            subtitle: '현재 계정에서 로그아웃해요',
            onTap: () async {
              if (await showConfirmDialog(
                context,
                title: '로그아웃',
                message: '정말 로그아웃하시겠습니까?',
                confirmTitle: '로그아웃',
                isDestructive: true,
              )) {
                bloc.add(const SignOutConfirmed());
              }
            },
          ),
          _Row(
            icon: Icons.person_remove,
            title: '회원 탈퇴',
            subtitle: '계정과 모든 데이터를 삭제해요',
            isDestructive: true,
            onTap: () async {
              if (await showConfirmDialog(
                context,
                title: '회원 탈퇴',
                message: '모든 데이터가 삭제됩니다. 방장인 스터디는 가장 오래된 멤버에게 방장이 자동으로 위임됩니다. 정말 탈퇴하시겠습니까?',
                confirmTitle: '탈퇴하기',
                isDestructive: true,
              )) {
                bloc.add(AccountDeletionConfirmed(user.provider));
              }
            },
          ),
        ]),
        _Section('앱 정보', [
          _Row(
            icon: Icons.cleaning_services,
            title: '이미지 캐시 비우기',
            subtitle: '저장된 이미지 캐시를 삭제해 공간을 확보해요',
            trailing: switch (state.cacheSize) {
              Loaded(:final value) => Text(
                '${(value / 1024 / 1024).toStringAsFixed(1)}MB',
                style: FMTypography.caption,
              ),
              Failed() => Text('계산 실패', style: FMTypography.caption),
              _ => const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            },
            onTap: () => bloc.add(const ImageCacheCleared()),
          ),
          FutureBuilder(
            future: _details,
            builder: (_, snapshot) => _Row(
              icon: Icons.info,
              title: 'FlyMate ${snapshot.data?.appVersion ?? ''}',
              subtitle: '더 나은 면접 연습을 함께 만들어요',
            ),
          ),
        ]),
        if (state.isProcessing)
          const Center(child: CircularProgressIndicator()),
      ],
    );
  }

  static TimeOfDay _reminderTime(SettingsState state) => TimeOfDay(
    hour: state.reminderMinutes ~/ 60,
    minute: state.reminderMinutes % 60,
  );

  Future<void> _pickReminderTime(
    BuildContext context,
    SettingsState state,
  ) async {
    final bloc = context.read<SettingsBloc>();
    final time = await showTimePicker(
      context: context,
      initialTime: _reminderTime(state),
    );
    if (time != null) {
      bloc.add(SmileReminderTimeChanged(time.hour * 60 + time.minute));
    }
  }

  Future<void> _promptPermission(BuildContext context) async {
    if (await showConfirmDialog(
      context,
      title: '알림 권한이 꺼져 있어요',
      message: '기기 설정에서 FlyMate 알림을 허용해 주세요.',
      confirmTitle: '설정 열기',
    )) {
      unawaited(
        AppSettings.openAppSettings(type: AppSettingsType.notification),
      );
    }
  }

  Future<void> _compose(
    BuildContext context, {
    required String subject,
    required String body,
  }) async {
    final isOpened = await context.read<SupportMail>().compose(
      subject: subject,
      body: body,
    );
    if (!isOpened && context.mounted) await showMailUnavailable(context);
  }
}

Future<void> showMailUnavailable(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('메일 앱을 열 수 없어요'),
    content: const Text(
      '메일 앱을 설정한 뒤 다시 시도해 주세요. 문의 주소는 ${AppConstants.supportEmail}입니다.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('확인'),
      ),
    ],
  ),
);

String contactMailBody(User user) =>
    '''
안녕하세요. FlyMate 이용 중 문의드려요.

문의 내용:


--------------------
아래 정보는 문의 확인을 위해 자동으로 입력되었어요.
회원 ID: ${user.id}
계정: ${user.displayEmail}
''';

String verificationMailBody(User user) =>
    '''
안녕하세요. FlyMate 현직자 인증을 신청합니다.

■ 아래 두 가지를 첨부해 주세요
1. 본인 아이디를 손으로 적은 종이와 함께 촬영한 신분증 사진
2. 재직증명서 또는 최종합격증명서

확인 후 프로필에 현직자 뱃지를 달아드려요.

--------------------
아래 정보는 인증 확인을 위해 자동으로 입력되었어요.
회원 ID: ${user.id}
계정: ${user.displayEmail}
직군(승무원/아나운서 등):
''';

class _ProfileCard extends StatelessWidget {
  const _ProfileCard(this.user);

  final User user;

  @override
  Widget build(BuildContext context) => FMCard(
    child: Row(
      children: [
        FMProfileImage(url: user.profileImageUrl, name: user.name, size: 60),
        const SizedBox(width: FMSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      user.name,
                      overflow: TextOverflow.ellipsis,
                      style: FMTypography.title,
                    ),
                  ),
                  FMVerifiedBadge(userId: user.id),
                ],
              ),
              Text(
                user.displayEmail,
                overflow: TextOverflow.ellipsis,
                style: FMTypography.caption.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => Navigator.push(context, ProfileEditPage.route()),
          child: const Text('편집', semanticsLabel: '프로필 편집'),
        ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.rows);

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: FMSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: FMSpacing.md,
            bottom: FMSpacing.xs,
          ),
          child: Semantics(
            header: true,
            child: Text(title, style: FMTypography.captionStrong),
          ),
        ),
        FMCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final (index, row) in rows.indexed) ...[
                  // 글자 시작 자리에 맞춘 구분선
                  if (index > 0) const Divider(height: 0.5, indent: 56),
                  row,
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.isDestructive = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool isDestructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListTile(
      leading: Icon(icon, color: isDestructive ? c.destructive : c.accent),
      title: Text(
        title,
        style: FMTypography.authorName.copyWith(
          color: isDestructive ? c.destructive : c.label,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: FMTypography.caption.copyWith(color: c.secondaryLabel),
            ),
      trailing:
          trailing ??
          (onTap == null
              ? null
              : Icon(Icons.chevron_right, color: c.secondaryLabel)),
      onTap: onTap,
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    secondary: Icon(icon, color: context.colors.accent),
    title: Text(title, style: FMTypography.authorName),
    subtitle: Text(
      subtitle,
      style: FMTypography.caption.copyWith(
        color: context.colors.secondaryLabel,
      ),
    ),
    value: value,
    onChanged: onChanged,
  );
}
