import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/repositories/repositories.dart';
import '../design_system/design_system.dart';
import '../features/auth/login_bloc.dart';
import '../features/auth/login_view.dart';
import '../features/bug_report/bug_report.dart';
import '../features/onboarding/onboarding_view.dart';
import '../features/terms_consent/terms_consent_view.dart';
import '../services/analytics.dart';
import '../services/social_sign_in.dart';
import 'app_bloc.dart';
import 'main_tab_view.dart';
import 'session_cubit.dart';
import 'splash_view.dart';

/// 저장소·서비스는 이 위젯 위의 RepositoryProvider가 공급한다.
class FlyMateApp extends StatefulWidget {
  const FlyMateApp({super.key});

  @override
  State<FlyMateApp> createState() => _FlyMateAppState();
}

class _FlyMateAppState extends State<FlyMateApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) => SessionCubit(context.read<AppBloc>().state.user),
    child: MultiBlocListener(
      listeners: [
        BlocListener<AppBloc, AppState>(
          listenWhen: (previous, current) => previous.user != current.user,
          listener: (context, state) =>
              context.read<SessionCubit>().update(state.user),
        ),
        BlocListener<AppBloc, AppState>(
          listenWhen: (previous, current) =>
              previous.user != null && current.user?.id != previous.user?.id,
          listener: (_, _) =>
              _navigator.currentState?.popUntil((route) => route.isFirst),
        ),
      ],
      child: MaterialApp(
        title: 'FlyMate',
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        theme: FMTheme.light,
        darkTheme: FMTheme.dark,
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) =>
            BlocSelector<AppBloc, AppState, Set<String>>(
              selector: (state) => state.verifiedUserIds,
              builder: (_, ids) => VerifiedUsersScope(
                userIds: ids,
                child: ShakeToReport(navigatorKey: _navigator, child: child!),
              ),
            ),
        home: const RootView(),
      ),
    ),
  );
}

/// 앱 단계에 맞는 화면을 고르고, 인증이 확인될 때까지 스플래시로 덮는다.
class RootView extends StatefulWidget {
  const RootView({super.key});

  static const minimumSplash = Duration(milliseconds: 1450);
  static const reducedMotionSplash = Duration(milliseconds: 700);

  /// 네트워크가 멈춰도 스플래시에 갇히지 않도록 이 시간이 지나면 로그인 화면으로 넘어간다.
  static const maximumSplash = Duration(seconds: 6);

  @override
  State<RootView> createState() => _RootViewState();
}

class _RootViewState extends State<RootView> {
  final _watch = Stopwatch()..start();
  final _timers = <Timer>[];
  var _isMinimumElapsed = false;
  var _isSplashResolved = false;

  @override
  void initState() {
    super.initState();
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    _timers
      ..add(
        Timer(
          reduceMotion ? RootView.reducedMotionSplash : RootView.minimumSplash,
          () {
            setState(() => _isMinimumElapsed = true);
            if (context.read<AppBloc>().state.isResolved) {
              _resolve(timedOut: false);
            }
          },
        ),
      )
      ..add(
        Timer(RootView.maximumSplash, () {
          if (_isSplashResolved) return;
          _resolve(timedOut: true);
          context.read<AppBloc>().add(const SplashTimedOut());
        }),
      );
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  /// 로그인 화면조차 못 보고 이탈한 사람이 여기서 막혔는지 판별할 유일한 단서다.
  void _resolve({required bool timedOut}) {
    if (_isSplashResolved) return;
    _isSplashResolved = true;
    context.read<Analytics>().track(AnalyticsEvents.splashResolved, {
      'timed_out': '$timedOut',
      'duration_ms': '${_watch.elapsedMilliseconds}',
    });
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<AppBloc, AppState>(
    listenWhen: (previous, current) =>
        !previous.isResolved && current.isResolved,
    listener: (_, _) {
      if (_isMinimumElapsed) _resolve(timedOut: false);
    },
    buildWhen: (previous, current) =>
        previous.stage != current.stage ||
        previous.user?.id != current.user?.id,
    builder: (context, state) {
      final stage = _isMinimumElapsed ? state.stage : AppStage.splash;
      return AnnotatedRegion(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 300),
          child: KeyedSubtree(
            key: ValueKey((stage, state.user?.id)),
            child: _content(context, stage),
          ),
        ),
      );
    },
  );

  Widget _content(BuildContext context, AppStage stage) {
    final app = context.read<AppBloc>();
    return switch (stage) {
      .splash => const SplashView(),
      .login => BlocProvider(
        create: (context) => LoginBloc(
          auth: context.read<AuthRepository>(),
          socialSignIn: context.read<SocialSignIn>(),
          analytics: context.read<Analytics>(),
        ),
        child: const LoginView(),
      ),
      .onboarding => OnboardingView(
        onCompleted: () => app.add(const OnboardingCompleted()),
        onFirstUploadRequested: () =>
            app.add(const OnboardingCompleted(startsUpload: true)),
        onNotificationPermissionRequested: () =>
            app.add(const PushPermissionRequested()),
      ),
      .terms => TermsConsentView(onAgreed: () => app.add(const TermsAgreed())),
      .main => const MainTabView(),
    };
  }
}
