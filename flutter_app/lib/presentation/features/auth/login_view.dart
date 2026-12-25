import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/app_constants.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'login_bloc.dart';

class LoginView extends StatelessWidget {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.login,
    child: BlocListener<LoginBloc, LoginState>(
      listenWhen: (previous, current) =>
          previous.error != current.error ||
          previous.hiddenLogin != current.hiddenLogin,
      listener: _onStateChanged,
      child: const Scaffold(body: _LoginBody()),
    ),
  );

  Future<void> _onStateChanged(BuildContext context, LoginState state) async {
    final bloc = context.read<LoginBloc>();
    if (state.error case final error?) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('로그인 실패'),
          content: Text(error.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인'),
            ),
          ],
        ),
      );
      bloc.add(const LoginErrorDismissed());
      return;
    }
    switch (state.hiddenLogin) {
      case HiddenLogin.none:
        break;
      case HiddenLogin.email:
        await showFMSheet<void>(
          context,
          builder: (_) =>
              BlocProvider.value(value: bloc, child: const _EmailLoginSheet()),
        );
        bloc.add(const HiddenLoginDismissed());
      case HiddenLogin.stagingAccounts:
        final account = await showDialog<StagingAccount>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('테스트 계정 로그인'),
            children: [
              for (final account in StagingAccount.values)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, account),
                  child: Text(account.title),
                ),
            ],
          ),
        );
        bloc.add(
          account == null
              ? const HiddenLoginDismissed()
              : StagingAccountSelected(account),
        );
    }
  }
}

class _LoginBody extends StatelessWidget {
  const _LoginBody();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bloc = context.read<LoginBloc>();
    final isLoading = context.select((LoginBloc b) => b.state.isLoading);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FMSpacing.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: FMSizing.formWidth),
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => bloc.add(const LogoTapped()),
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      gradient: FMColors.brandGradient,
                      borderRadius: BorderRadius.circular(FMRadius.hero),
                      boxShadow: [
                        BoxShadow(
                          color: FMColors.sky.withValues(alpha: 0.3),
                          blurRadius: 22,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.flight,
                      size: 46,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: FMSpacing.lg),
                Text(
                  'FlyMate',
                  style: FMTypography.heroTitle.copyWith(
                    fontSize: 34,
                    color: c.label,
                  ),
                ),
                const SizedBox(height: FMSpacing.xs),
                Text(
                  '함께 연습하고, 더 나은 나를 발견하세요',
                  textAlign: TextAlign.center,
                  style: FMTypography.body.copyWith(color: c.secondaryLabel),
                ),
                const SizedBox(height: 72),
                FMCard(
                  padding: const EdgeInsets.all(FMSpacing.lg),
                  child: Column(
                    children: [
                      Text(
                        '간편하게 시작하기',
                        style: FMTypography.captionStrong.copyWith(
                          color: c.secondaryLabel,
                        ),
                      ),
                      const SizedBox(height: FMSpacing.md),
                      FMButton(
                        title: 'Apple로 계속하기',
                        isLoading: isLoading,
                        onPressed: () => bloc.add(const AppleLoginRequested()),
                      ),
                      const SizedBox(height: FMSpacing.md),
                      FMButton(
                        title: '카카오로 계속하기',
                        style: FMButtonStyle.secondary,
                        isLoading: isLoading,
                        onPressed: () => bloc.add(const KakaoLoginRequested()),
                      ),
                      const SizedBox(height: FMSpacing.md),
                      const _AgreementNotice(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 가입/로그인 전 약관 동의 고지 (App Store Guideline 1.2)
class _AgreementNotice extends StatefulWidget {
  const _AgreementNotice();

  @override
  State<_AgreementNotice> createState() => _AgreementNoticeState();
}

class _AgreementNoticeState extends State<_AgreementNotice> {
  late final _terms = _recognizer(ServiceUrls.termsOfService);
  late final _privacy = _recognizer(ServiceUrls.privacyPolicy);

  static TapGestureRecognizer _recognizer(String url) =>
      TapGestureRecognizer()..onTap = () => launchUrl(Uri.parse(url));

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(
      color: context.colors.accent,
      decoration: TextDecoration.underline,
      decorationColor: context.colors.accent,
    );
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: '계속하면 FlyMate '),
          TextSpan(text: '이용약관', style: link, recognizer: _terms),
          const TextSpan(text: ' 및 '),
          TextSpan(text: '개인정보처리방침', style: link, recognizer: _privacy),
          const TextSpan(
            text: '에 동의하는 것으로 간주됩니다. 부적절한 콘텐츠와 악성 사용자에게는 무관용 원칙이 적용됩니다.',
          ),
        ],
      ),
      textAlign: TextAlign.center,
      style: FMTypography.caption2.copyWith(
        color: context.colors.secondaryLabel,
      ),
    );
  }
}

class _EmailLoginSheet extends StatefulWidget {
  const _EmailLoginSheet();

  @override
  State<_EmailLoginSheet> createState() => _EmailLoginSheetState();
}

class _EmailLoginSheetState extends State<_EmailLoginSheet> {
  var _email = '';
  var _password = '';

  @override
  Widget build(BuildContext context) => BlocListener<LoginBloc, LoginState>(
    listenWhen: (previous, current) => previous.user != current.user,
    listener: (context, _) => Navigator.pop(context),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        FMSpacing.lg,
        0,
        FMSpacing.lg,
        FMSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('이메일 로그인', style: FMTypography.headline),
          const SizedBox(height: FMSpacing.md),
          FMTextField(
            title: '이메일',
            placeholder: '이메일을 입력하세요',
            keyboardType: TextInputType.emailAddress,
            onChanged: (value) => _email = value,
          ),
          const SizedBox(height: FMSpacing.md),
          FMTextField(
            title: '비밀번호',
            placeholder: '비밀번호를 입력하세요',
            obscureText: true,
            onChanged: (value) => _password = value,
          ),
          const SizedBox(height: FMSpacing.lg),
          BlocSelector<LoginBloc, LoginState, bool>(
            selector: (state) => state.isLoading,
            builder: (context, isLoading) => FMButton(
              title: '로그인',
              isLoading: isLoading,
              onPressed: () => context.read<LoginBloc>().add(
                EmailLoginSubmitted(email: _email, password: _password),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
