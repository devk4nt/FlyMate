import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

class OnboardingPage {
  const OnboardingPage(this.title, this.description, this.caption, this.icon);

  final String title;
  final String description;
  final String caption;
  final IconData icon;
}

const onboardingPages = [
  OnboardingPage(
    '면접 영상을 올려보세요',
    '모의 면접 영상을 스터디원과 공유하고 객관적인 시선으로 연습해요.',
    '나의 모의 면접',
    Icons.videocam,
  ),
  OnboardingPage(
    '필요한 순간에 피드백을 받아요',
    '영상 속 정확한 시점에 의견을 남겨 개선할 부분을 빠르게 확인해요.',
    '00:42 피드백',
    Icons.access_time_filled,
  ),
  OnboardingPage(
    '서로 돕고 함께 성장해요',
    '멤버의 활동과 응원을 확인하고 서로 피드백을 주고받아요.',
    '함께 만드는 성장',
    Icons.groups,
  ),
  OnboardingPage(
    '알림을 켜주세요',
    '스터디 가입 신청과 승인, 내 영상에 달린 피드백, 나를 언급한 멘션을 놓치지 않으려면 알림이 꼭 필요해요.',
    '가입 신청 · 피드백 · 멘션',
    Icons.notifications_active,
  ),
  OnboardingPage(
    '첫 영상을 올려보세요',
    '짧은 연습 영상을 올리면 다른 사람들이 피드백을 남겨줘요.',
    '첫 영상 올리기',
    Icons.video_call,
  ),
];

/// 현재 페이지 인덱스만 관리한다.
class OnboardingCubit extends Cubit<int> {
  OnboardingCubit() : super(0);

  /// 알림 권한 페이지 — CTA가 시스템 권한 팝업을 띄운다
  static const notificationPage = 3;
  static const lastPage = 4;

  bool get isNotificationPage => state == notificationPage;
  bool get isLastPage => state == lastPage;

  void pageChanged(int page) => emit(page);

  void next() => emit((state + 1).clamp(0, lastPage));
}

class OnboardingView extends StatelessWidget {
  const OnboardingView({
    super.key,
    required this.onCompleted,
    required this.onFirstUploadRequested,
    required this.onNotificationPermissionRequested,
  });

  final VoidCallback onCompleted;
  final VoidCallback onFirstUploadRequested;
  final VoidCallback onNotificationPermissionRequested;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => OnboardingCubit(),
    child: TrackedScreen(
      name: Screens.onboarding,
      child: _OnboardingBody(this),
    ),
  );
}

class _OnboardingBody extends StatefulWidget {
  const _OnboardingBody(this.callbacks);

  final OnboardingView callbacks;

  @override
  State<_OnboardingBody> createState() => _OnboardingBodyState();
}

class _OnboardingBodyState extends State<_OnboardingBody> {
  final _controller = PageController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cubit = context.watch<OnboardingCubit>();
    final (primaryTitle, primaryHint) = switch (cubit.state) {
      OnboardingCubit.lastPage => (
        '첫 영상 올리고 피드백 받기',
        '온보딩을 완료하고 첫 영상 업로드 화면으로 이동합니다',
      ),
      OnboardingCubit.notificationPage => ('알림 켜기', '알림 권한 요청 팝업을 표시합니다'),
      _ => ('다음', '다음 소개 페이지로 이동합니다'),
    };
    final showsLater = cubit.isLastPage || cubit.isNotificationPage;

    return BlocListener<OnboardingCubit, int>(
      listener: (context, page) {
        if (_controller.page?.round() == page) return;
        if (MediaQuery.disableAnimationsOf(context)) {
          _controller.jumpToPage(page);
        } else {
          _controller.animateToPage(
            page,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: FMSpacing.xl,
              vertical: FMSpacing.md,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const FMAppIcon(size: 40),
                    const SizedBox(width: FMSpacing.sm),
                    Text(
                      'FlyMate',
                      style: FMTypography.title.copyWith(color: c.brandTitle),
                    ),
                    const SizedBox(width: FMSpacing.sm),
                    Expanded(
                      child: Text(
                        '함께 연습하고, 더 자신 있게',
                        textAlign: TextAlign.end,
                        style: FMTypography.caption.copyWith(
                          color: c.secondaryLabel,
                        ),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: PageView(
                    controller: _controller,
                    onPageChanged: cubit.pageChanged,
                    children: [
                      for (final page in onboardingPages) _PageContent(page),
                    ],
                  ),
                ),
                const SizedBox(height: FMSpacing.sm),
                Semantics(
                  label:
                      '총 ${onboardingPages.length}페이지 중 ${cubit.state + 1}페이지',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < onboardingPages.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(
                            horizontal: FMSpacing.xxs,
                          ),
                          width: i == cubit.state ? 28 : 8,
                          height: 8,
                          decoration: ShapeDecoration(
                            shape: const StadiumBorder(),
                            color: i == cubit.state
                                ? c.primaryAction
                                : c.border,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: FMSpacing.md),
                Semantics(
                  hint: primaryHint,
                  child: FMButton(
                    title: primaryTitle,
                    onPressed: () {
                      if (cubit.isLastPage) {
                        widget.callbacks.onFirstUploadRequested();
                        return;
                      }
                      if (cubit.isNotificationPage) {
                        widget.callbacks.onNotificationPermissionRequested();
                      }
                      cubit.next();
                    },
                  ),
                ),
                const SizedBox(height: FMSpacing.xs),
                FMButton(
                  title: showsLater ? '나중에 할게요' : '건너뛰기',
                  style: FMButtonStyle.text,
                  // 알림 페이지에서는 권한 없이 온보딩을 계속 진행한다
                  onPressed: cubit.isNotificationPage
                      ? cubit.next
                      : widget.callbacks.onCompleted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PageContent extends StatelessWidget {
  const _PageContent(this.page);

  final OnboardingPage page;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        child: MergeSemantics(
          child: Column(
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  width: 244,
                  child: FMCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: FMSpacing.xxl,
                      horizontal: FMSpacing.md,
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: c.supportSurface,
                          child: Icon(page.icon, size: 46, color: c.brandTitle),
                        ),
                        const SizedBox(height: FMSpacing.md),
                        FMTag(page.caption, color: c.brandTitle),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: FMSpacing.xl),
              Text(
                page.title,
                textAlign: TextAlign.center,
                style: FMTypography.heroTitle.copyWith(color: c.brandTitle),
              ),
              const SizedBox(height: FMSpacing.sm),
              Text(
                page.description,
                textAlign: TextAlign.center,
                style: FMTypography.body.copyWith(color: c.secondaryLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
