import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart'
    show KakaoSdk;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show FlutterAuthClientOptions, Supabase;

import 'core/app_config.dart';
import 'core/video_cache.dart';
import 'data/repositories/auth_repository_impl.dart';
import 'data/repositories/feedback_repository_impl.dart';
import 'data/repositories/quick_feedback_repository_impl.dart';
import 'data/repositories/recruit_repository_impl.dart';
import 'data/repositories/study_repository_impl.dart';
import 'data/repositories/user_repositories_impl.dart';
import 'data/repositories/video_repository_impl.dart';
import 'data/services/legacy_session.dart';
import 'domain/repositories/repositories.dart';
import 'presentation/app/app.dart';
import 'presentation/app/app_bloc.dart';
import 'presentation/services/analytics.dart';
import 'presentation/services/device_services.dart';
import 'presentation/services/notifications_service.dart';
import 'presentation/services/push_registration.dart';
import 'presentation/services/social_sign_in.dart';
import 'presentation/services/video_processor.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  if (!AppConfig.hasBackend) return runApp(const _MissingConfigApp());

  final notifications = LocalNotifications();
  final (analytics, push) = await _initializeFirebase(notifications);
  try {
    await notifications.initialize();
  } catch (e) {
    debugPrint('로컬 알림 초기화 실패: $e');
  }
  if (AppConfig.kakaoAppKey.isNotEmpty) {
    await KakaoSdk.init(nativeAppKey: AppConfig.kakaoAppKey);
  }
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
    // 초대 링크의 `?code=`를 OAuth 콜백으로 오인하지 않게 한다 (로그인은 모두 토큰 방식)
    authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
  );
  final client = Supabase.instance.client;
  await restoreLegacySession(client, supabaseUrl: AppConfig.supabaseUrl);
  final preferences = SharedPreferencesAsync();

  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>(
          create: (_) => AuthRepositoryImpl(client, preferences),
        ),
        RepositoryProvider<StudyRepository>(
          create: (_) => StudyRepositoryImpl(client),
        ),
        RepositoryProvider<VideoRepository>(
          create: (_) => VideoRepositoryImpl(client),
        ),
        RepositoryProvider<FeedbackRepository>(
          create: (_) => FeedbackRepositoryImpl(client),
        ),
        RepositoryProvider<FeedbackCommentRepository>(
          create: (_) => FeedbackCommentRepositoryImpl(client),
        ),
        RepositoryProvider<QuickFeedbackRepository>(
          create: (_) => QuickFeedbackRepositoryImpl(client),
        ),
        RepositoryProvider<RecruitRepository>(
          create: (_) => RecruitRepositoryImpl(client),
        ),
        RepositoryProvider<NotificationRepository>(
          create: (_) => NotificationRepositoryImpl(client),
        ),
        RepositoryProvider<UserRepository>(
          create: (_) => UserRepositoryImpl(client),
        ),
        RepositoryProvider<ReportRepository>(
          create: (_) => ReportRepositoryImpl(client),
        ),
        RepositoryProvider<BlockRepository>(
          create: (_) => BlockRepositoryImpl(client),
        ),
        RepositoryProvider<Analytics>.value(value: analytics),
        RepositoryProvider<PushService>.value(value: push),
        RepositoryProvider.value(value: notifications),
        RepositoryProvider.value(value: preferences),
        RepositoryProvider(
          create: (context) =>
              PushRegistration(push, context.read<UserRepository>()),
        ),
        RepositoryProvider(create: (_) => const SocialSignIn()),
        RepositoryProvider(
          lazy: false,
          create: (_) {
            final cache = VideoCache();
            unawaited(cache.purgeStale());
            return cache;
          },
        ),
        RepositoryProvider(create: (_) => const VideoProcessor()),
        RepositoryProvider(create: (_) => const ImageDiskCache()),
        RepositoryProvider(create: (_) => const SupportMail()),
      ],
      child: BlocProvider(
        lazy: false,
        create: (context) => AppBloc(
          auth: context.read<AuthRepository>(),
          users: context.read<UserRepository>(),
          push: push,
          registration: context.read<PushRegistration>(),
          preferences: preferences,
          analytics: analytics,
          links: AppLinks().uriLinkStream,
        )..add(const AppStarted()),
        child: const FlyMateApp(),
      ),
    ),
  );
}

/// Firebase 설정 파일이 없는 빌드(개발·CI)에서도 앱이 뜨도록 분석·푸시만 끈다.
Future<(Analytics, PushService)> _initializeFirebase(
  LocalNotifications notifications,
) async {
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase 없이 실행합니다: $e');
    return (const NoopAnalytics(), const NoopPushService());
  }
  final crashlytics = FirebaseCrashlytics.instance;
  await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
  FlutterError.onError = crashlytics.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(crashlytics.recordError(error, stack, fatal: true));
    return true;
  };
  final push = FirebasePushService(FirebaseMessaging.instance, notifications);
  await push.enableForegroundPresentation();
  return (FirebaseAnalyticsService(FirebaseAnalytics.instance), push);
}

/// `--dart-define-from-file` 없이 실행한 개발자에게 원인을 알려준다.
class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '서버 설정이 없습니다.\n'
            'flutter run --dart-define-from-file=config/staging.json',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );
}
