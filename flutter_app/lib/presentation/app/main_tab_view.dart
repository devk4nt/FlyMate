import 'dart:async';

import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_constants.dart';
import '../../domain/entities/notification.dart';
import '../../domain/repositories/repositories.dart';
import '../design_system/design_system.dart';
import '../features/feedback/feedback_tab_view.dart';
import '../features/notification/notification_bloc.dart';
import '../features/notification/notification_view.dart';
import '../features/quick_feedback/quick_feedback_view.dart';
import '../features/recruit/recruit_list_view.dart';
import '../features/settings/profile_edit_view.dart';
import '../features/settings/settings_view.dart';
import '../features/study/member_views.dart';
import '../features/study/study_list_bloc.dart';
import '../features/study/study_list_view.dart';
import '../features/video/video_feed_bloc.dart';
import '../features/video/video_feed_view.dart';
import '../features/video/video_upload_bloc.dart';
import '../features/video/video_upload_view.dart';
import '../services/analytics.dart';
import 'app_bloc.dart';
import 'deep_link.dart';
import 'session_cubit.dart';

enum AppTab {
  study('스터디', Icons.groups_outlined, Icons.groups, Screens.studyList),
  recruit(
    '모집',
    Icons.person_add_alt,
    Icons.person_add_alt_1,
    Screens.recruitList,
  ),
  feedback('피드백', Icons.forum_outlined, Icons.forum, Screens.feedbackList),
  settings('설정', Icons.settings_outlined, Icons.settings, Screens.settings);

  const AppTab(this.title, this.icon, this.selectedIcon, this.screen);

  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final String screen;
}

class TabCubit extends Cubit<AppTab> {
  TabCubit() : super(AppTab.study);

  void select(AppTab tab) => emit(tab);
}

class MainTabView extends StatelessWidget {
  const MainTabView({super.key});

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => TabCubit()),
      BlocProvider(
        create: (context) => StudyListBloc(
          studies: context.read<StudyRepository>(),
          quickFeedback: context.read<QuickFeedbackRepository>(),
          recruit: context.read<RecruitRepository>(),
        )..add(const StudyListStarted()),
      ),
      BlocProvider(
        create: (context) => NotificationBloc(
          repository: context.read<NotificationRepository>(),
          userId: context.currentUserId,
        )..add(const NotificationsStarted()),
      ),
    ],
    child: const _MainTabBody(),
  );
}

class _MainTabBody extends StatefulWidget {
  const _MainTabBody();

  @override
  State<_MainTabBody> createState() => _MainTabBodyState();
}

class _MainTabBodyState extends State<_MainTabBody> {
  final _visited = {AppTab.study};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
  }

  @override
  void dispose() {
    _updateBadge(0);
    super.dispose();
  }

  static void _updateBadge(int count) =>
      unawaited(AppBadgePlus.updateBadge(count).catchError((Object _) {}));

  // MARK: - 시작 안내

  /// 화면이 겹치지 않도록 하나씩 보여준다: 첫 업로드 또는 링크 → 이름 설정 → 공지
  Future<void> _start() async {
    final app = context.read<AppBloc>();
    if (app.state.startsFirstUpload) {
      app.add(const FirstUploadHandled());
      final studies = context.read<StudyListBloc>();
      final didUpload = await Navigator.push(
        context,
        VideoUploadPage.route(const QuickFeedbackUpload()),
      );
      if ((didUpload ?? false) && !studies.isClosed) {
        studies.add(const QuickFeedbackRefreshed());
      }
    }
    if (!mounted) return;
    await _openPendingLink();
    if (!mounted) return;
    await _promptNameSetup();
    if (!mounted || app.state.didShowOnboarding) return;
    await _showStartupAnnouncement();
  }

  /// 임시 이름으로 가입한 사용자에게 한 번만 이름 설정을 권한다.
  Future<void> _promptNameSetup() async {
    final user = context.read<SessionCubit>().state;
    if (user == null || !user.hasPlaceholderName) return;
    final preferences = context.read<SharedPreferencesAsync>();
    if (await preferences.getBool(PreferenceKeys.hasPromptedNameSetup) ??
        false) {
      return;
    }
    await preferences.setBool(PreferenceKeys.hasPromptedNameSetup, true);
    if (!mounted) return;
    await Navigator.push(context, ProfileEditPage.route(isNameSetup: true));
  }

  Future<void> _showStartupAnnouncement() async {
    final repository = context.read<NotificationRepository>();
    final notifications = context.read<NotificationBloc>();
    // 홈이 먼저 보인 뒤에 띄운다
    await Future<void>.delayed(const Duration(milliseconds: 800));
    try {
      final announcement = await repository.fetchStartupAnnouncement();
      // 그 사이 다른 화면으로 이동했다면 방해하지 않고 다음 실행 때 보여준다
      if (announcement == null || !mounted || !_isOnTop) return;
      await showAnnouncement(context, announcement);
      await repository.markAsRead(announcement.id);
      if (!notifications.isClosed) {
        notifications.add(const UnreadCountRefreshed());
      }
    } catch (e) {
      debugPrint('시작 공지 표시 실패: $e');
    }
  }

  bool get _isOnTop => ModalRoute.of(context)?.isCurrent ?? false;

  // MARK: - 링크

  Future<void> _openPendingLink() async {
    final app = context.read<AppBloc>();
    final link = app.state.pendingLink;
    if (link == null) return;
    app.add(const DeepLinkHandled());
    await _open(link);
  }

  Future<void> _open(DeepLink link) async {
    // 열려 있던 화면을 닫고 이동해 뒤로 가기가 탭 화면으로 돌아오게 한다
    Navigator.popUntil(context, (route) => route.isFirst);
    context.read<TabCubit>().select(
      link is RecruitLink ? AppTab.recruit : AppTab.study,
    );
    final studies = context.read<StudyRepository>();
    final videos = context.read<VideoRepository>();
    try {
      switch (link) {
        case RecruitLink():
          break;
        case InviteLink(:final code):
          await openJoinStudy(context, inviteCode: code);
        case QuickFeedbackLink():
          final list = context.read<StudyListBloc>();
          await Navigator.push(context, QuickFeedbackHubPage.route());
          if (!list.isClosed) list.add(const QuickFeedbackRefreshed());
        case StudyLink(:final studyId):
          final study = await studies.fetchStudy(studyId);
          if (mounted) await openStudy(context, study);
        case JoinRequestsLink(:final studyId):
          final study = await studies.fetchStudy(studyId);
          if (!mounted) return;
          final opened = openStudy(context, study);
          unawaited(Navigator.push(context, JoinRequestsPage.route(studyId)));
          await opened;
        case VideoLink(:final videoId, :final feedbackId):
          final video = await videos.fetchVideo(videoId);
          final study = await studies.fetchStudy(video.studyId);
          if (!mounted) return;
          final opened = openStudy(context, study);
          unawaited(
            Navigator.push(
              context,
              VideoFeedPage.route(
                scope: StudyFeed(video.studyId),
                initialVideoId: videoId,
                focusedFeedbackId: feedbackId,
              ),
            ),
          );
          await opened;
      }
    } catch (e) {
      // 삭제된 영상이나 탈퇴한 스터디를 가리키는 오래된 알림
      debugPrint('링크 열기 실패: $e');
      if (mounted) {
        showToast(context, '내용을 열 수 없어요. 삭제되었거나 연결이 불안정해요.');
      }
    }
  }

  void _showNotifications() {
    final bloc = context.read<NotificationBloc>()
      ..add(const NotificationsOpened());
    unawaited(
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => BlocProvider.value(
            value: bloc,
            child: NotificationListView(onOpen: _openNotification),
          ),
        ),
      ),
    );
  }

  void _openNotification(AppNotification notification) {
    final link = DeepLink.fromPush({
      'type': notification.type.rawValue,
      'videoId': ?notification.videoId,
      'feedbackId': ?notification.feedbackId,
      'studyId': ?notification.studyId,
      'recruitPostId': ?notification.recruitPostId,
      'quickFeedbackRequestId': ?notification.quickFeedbackRequestId,
    });
    if (link != null) unawaited(_open(link));
  }

  // MARK: - Body

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<AppBloc, AppState>(
        listenWhen: (previous, current) =>
            previous.pendingLink != current.pendingLink &&
            current.pendingLink != null,
        listener: (_, _) => unawaited(_openPendingLink()),
      ),
      BlocListener<NotificationBloc, NotificationState>(
        listenWhen: (previous, current) =>
            previous.unreadCount != current.unreadCount,
        listener: (_, state) => _updateBadge(state.unreadCount),
      ),
      BlocListener<NotificationBloc, NotificationState>(
        listenWhen: (previous, current) => previous.latest != current.latest,
        listener: (context, state) {
          // 가입 신청 결과가 오면 '승인 대기 중'과 내 스터디가 달라진다
          if (state.latest?.type
              case .joinRequestApproved || .joinRequestRejected) {
            context.read<StudyListBloc>().add(const StudyListRefreshed());
          }
        },
      ),
      BlocListener<TabCubit, AppTab>(
        listener: (context, tab) {
          // 처음 여는 탭은 화면이 스스로 기록한다
          if (!_visited.add(tab)) {
            context.read<Analytics>().trackScreen(tab.screen);
          }
        },
      ),
    ],
    child: BlocBuilder<TabCubit, AppTab>(
      builder: (context, selected) => PopScope(
        // Android 뒤로 가기: 다른 탭에서는 첫 탭으로 돌아간다
        canPop: selected == AppTab.study,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) context.read<TabCubit>().select(AppTab.study);
        },
        child: Scaffold(
          body: IndexedStack(
            index: selected.index,
            children: [
              for (final tab in AppTab.values)
                // 열어 본 탭만 만들어 시작할 때의 네트워크 요청을 줄인다
                if (tab == selected || _visited.contains(tab))
                  _content(tab)
                else
                  const SizedBox.shrink(),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: selected.index,
            onDestinationSelected: (index) =>
                context.read<TabCubit>().select(AppTab.values[index]),
            destinations: [
              for (final tab in AppTab.values)
                NavigationDestination(
                  icon: Icon(tab.icon),
                  selectedIcon: Icon(tab.selectedIcon),
                  label: tab.title,
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _content(AppTab tab) => switch (tab) {
    .study => StudyListView(onNotificationTapped: _showNotifications),
    .recruit => const RecruitListView(),
    .feedback => FeedbackTabView(
      onFeedbackTapped: (feedback) => unawaited(
        _open(VideoLink(feedback.videoId, feedbackId: feedback.id)),
      ),
    ),
    .settings => const SettingsView(),
  };
}
