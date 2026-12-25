import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions.dart';
import '../../../domain/entities/quick_feedback.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../video/video_upload_bloc.dart';
import '../video/video_upload_view.dart';
import 'quick_feedback_blocs.dart';
import 'quick_feedback_detail_view.dart';
import 'quick_review_view.dart';

/// 스터디 없이 영상을 올리고 서로 피드백을 주고받는 허브
class QuickFeedbackHubPage extends StatelessWidget {
  const QuickFeedbackHubPage({super.key});

  static Route<void> route() => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) =>
          QuickFeedbackBloc(context.read<QuickFeedbackRepository>())
            ..add(const QuickFeedbackStarted()),
      child: const QuickFeedbackHubPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => TrackedScreen(
    name: Screens.quickFeedbackHub,
    child: MultiBlocListener(
      listeners: [
        BlocListener<QuickFeedbackBloc, QuickFeedbackState>(
          listenWhen: (previous, current) =>
              previous.claimed != current.claimed,
          listener: (context, state) => _openReview(context, state.claimed!),
        ),
        BlocListener<QuickFeedbackBloc, QuickFeedbackState>(
          listenWhen: (previous, current) =>
              !identical(previous.error, current.error),
          listener: (context, state) => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('빠른 피드백'),
              content: Text(state.error!.text),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인'),
                ),
              ],
            ),
          ),
        ),
      ],
      child: Scaffold(
        appBar: AppBar(title: const Text('빠른 피드백')),
        body: BlocBuilder<QuickFeedbackBloc, QuickFeedbackState>(
          builder: (context, state) => Stack(
            children: [
              LoadingStateView(
                state: state.dashboard,
                onRetry: () => context.read<QuickFeedbackBloc>().add(
                  const QuickFeedbackRefreshed(),
                ),
                builder: _Dashboard.new,
              ),
              if (state.isClaiming)
                const Positioned.fill(
                  child: AbsorbPointer(
                    child: ColoredBox(
                      color: Colors.black26,
                      child: Center(
                        child: FMCard(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: FMSpacing.sm,
                            children: [
                              CircularProgressIndicator(),
                              Text('영상을 배정하는 중...'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  static Future<void> _openReview(
    BuildContext context,
    ClaimedQuickFeedback claimed,
  ) async {
    final bloc = context.read<QuickFeedbackBloc>();
    final message = await Navigator.push(
      context,
      QuickReviewPage.route(claimed),
    );
    if (message != null && context.mounted) {
      showToast(context, message.text, type: message.type);
    }
    if (!bloc.isClosed) bloc.add(const QuickFeedbackRefreshed());
  }
}

/// 내 요청 상세를 열고, 닫으면 신고·차단한 내용이 반영되도록 [onReturn]을 부른다.
Future<void> openQuickFeedbackRequest(
  BuildContext context,
  QuickFeedbackRequest request,
  QuickFeedbackDashboard dashboard, {
  required VoidCallback onReturn,
}) async {
  await Navigator.push(
    context,
    QuickFeedbackDetailPage.route(request, dashboard.reviewsFor(request.id)),
  );
  onReturn();
}

class _Dashboard extends StatelessWidget {
  const _Dashboard(this.dashboard);

  static const _previewCount = 3;

  final QuickFeedbackDashboard dashboard;

  void _refresh(BuildContext context) {
    final bloc = context.read<QuickFeedbackBloc>();
    if (!bloc.isClosed) bloc.add(const QuickFeedbackRefreshed());
  }

  void _open(BuildContext context, QuickFeedbackRequest request) =>
      openQuickFeedbackRequest(
        context,
        request,
        dashboard,
        onReturn: () {
          if (context.mounted) _refresh(context);
        },
      );

  @override
  Widget build(BuildContext context) {
    final open = dashboard.myRequests
        .where((r) => r.status == QuickFeedbackRequestStatus.open)
        .firstOrNull;
    final past = [
      for (final r in dashboard.myRequests)
        if (r.id != open?.id) r,
    ];
    return RefreshIndicator(
      onRefresh: () =>
          context.read<QuickFeedbackBloc>().refresh(QuickFeedbackRefreshed.new),
      child: ListView(
        padding: const EdgeInsets.all(FMSpacing.md),
        children: [
          ..._available(context),
          const SizedBox(height: FMSpacing.lg),
          _uploadCard(context, isEnabled: open == null),
          if (open != null) ...[
            const SizedBox(height: FMSpacing.lg),
            const FMSectionHeader('진행 중인 내 요청'),
            _OpenRequestCard(request: open, onOpen: () => _open(context, open)),
          ],
          if (past.isNotEmpty) ...[
            const SizedBox(height: FMSpacing.lg),
            FMSectionHeader(
              '지난 요청',
              trailing: past.length > _previewCount
                  ? TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('내 요청 전체')),
                            body: ListView(
                              padding: const EdgeInsets.all(FMSpacing.md),
                              children: [
                                for (final request in dashboard.myRequests)
                                  QuickRequestRow(
                                    request: request,
                                    onTap: () => _open(context, request),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      child: const Text('전체 보기'),
                    )
                  : null,
            ),
            for (final request in past.take(_previewCount))
              QuickRequestRow(
                request: request,
                onTap: () => _open(context, request),
              ),
          ],
          if (dashboard.myRequests.isEmpty) ...[
            const SizedBox(height: FMSpacing.lg),
            const _HowItWorks(),
          ],
        ],
      ),
    );
  }

  List<Widget> _available(BuildContext context) {
    final requests = dashboard.availableRequests;
    return [
      FMSectionHeader(
        '내가 도울 수 있는 영상',
        trailing: requests.isEmpty ? null : FMTag('${requests.length}개 대기'),
      ),
      if (requests.isEmpty)
        const FMCard(
          child: FMEmptyState(
            icon: Icons.inbox_outlined,
            title: '지금은 기다리는 영상이 없어요',
            description: '새 요청이 생기면 여기에서 피드백할 수 있어요.',
          ),
        )
      else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: FMSpacing.sm),
          child: Text(
            '마음에 드는 영상을 골라 피드백을 남겨보세요',
            style: FMTypography.callout.copyWith(
              color: context.colors.secondaryLabel,
            ),
          ),
        ),
        for (final request in requests)
          Padding(
            padding: const EdgeInsets.only(bottom: FMSpacing.xs),
            child: _AvailableRequestCard(request),
          ),
      ],
    ];
  }

  Widget _uploadCard(BuildContext context, {required bool isEnabled}) => FMCard(
    color: context.colors.supportSurface,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('내 영상 피드백 받기', style: FMTypography.headline),
        Text(
          '영상을 올리면 다른 사람들이 피드백을 남겨줘요',
          style: FMTypography.callout.copyWith(
            color: context.colors.secondaryLabel,
          ),
        ),
        const SizedBox(height: FMSpacing.sm),
        FMButton(
          title: '내 영상 올리기',
          icon: Icons.video_call,
          onPressed: isEnabled
              ? () async {
                  final didUpload = await Navigator.push(
                    context,
                    VideoUploadPage.route(const QuickFeedbackUpload()),
                  );
                  if ((didUpload ?? false) && context.mounted) {
                    _refresh(context);
                  }
                }
              : null,
        ),
      ],
    ),
  );
}

class _AvailableRequestCard extends StatelessWidget {
  const _AvailableRequestCard(this.request);

  final QuickFeedbackRequest request;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      hint: '탭하면 이 영상을 배정받아 피드백을 작성합니다',
      child: FMCard(
        onTap: () => context.read<QuickFeedbackBloc>().add(
          QuickFeedbackClaimed(request.id),
        ),
        child: Row(
          children: [
            // 배정받기 전에는 영상 썸네일을 공개하지 않는다
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: c.secondaryBackground,
                borderRadius: BorderRadius.circular(FMRadius.sm),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock, color: c.secondaryLabel),
                  Text(
                    request.duration.minuteSecond,
                    style: FMTypography.caption2,
                  ),
                ],
              ),
            ),
            const SizedBox(width: FMSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: FMSpacing.xxs,
                children: [
                  FMTag(request.focusArea.title),
                  Text(
                    request.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FMTypography.authorName,
                  ),
                  Text(
                    '익명 요청 · ${request.createdAt.relativeString}',
                    style: FMTypography.caption.copyWith(
                      color: c.secondaryLabel,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: c.secondaryLabel),
          ],
        ),
      ),
    );
  }
}

class _OpenRequestCard extends StatelessWidget {
  const _OpenRequestCard({required this.request, required this.onOpen});

  final QuickFeedbackRequest request;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => FMCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                request.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: FMTypography.headline,
              ),
            ),
            PopupMenuButton<void>(
              tooltip: '요청 관리 메뉴',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => _confirmClose(context),
                  child: const Text('요청 종료'),
                ),
              ],
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(request.statusText, style: FMTypography.callout),
            ),
            Text(
              '${request.feedbackCount}/${request.targetFeedbackCount}',
              style: FMTypography.headline,
            ),
          ],
        ),
        const SizedBox(height: FMSpacing.xs),
        LinearProgressIndicator(
          value: request.targetFeedbackCount == 0
              ? 0
              : request.feedbackCount / request.targetFeedbackCount,
          semanticsLabel: '받은 피드백',
        ),
        const SizedBox(height: FMSpacing.sm),
        FMButton(
          title: '영상과 피드백 보기',
          style: FMButtonStyle.secondary,
          onPressed: onOpen,
        ),
      ],
    ),
  );

  Future<void> _confirmClose(BuildContext context) async {
    final bloc = context.read<QuickFeedbackBloc>();
    if (await showConfirmDialog(
      context,
      title: '요청을 종료할까요?',
      message: '종료한 요청은 다시 열 수 없어요.',
      confirmTitle: '요청 종료',
      isDestructive: true,
    )) {
      bloc.add(QuickFeedbackRequestClosed(request.id));
    }
  }
}

/// 내 빠른 피드백 요청 한 줄 (허브·피드백 탭 공용)
class QuickRequestRow extends StatelessWidget {
  const QuickRequestRow({
    super.key,
    required this.request,
    required this.onTap,
    this.subtitle,
  });

  final QuickFeedbackRequest request;
  final VoidCallback onTap;

  /// 없으면 요청 상태를 보여준다.
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: FMSpacing.xs),
    child: FMCard(
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 88,
            child: FMThumbnail(
              url: request.thumbnailUrl,
              aspectRatio: 16 / 9,
              showsPlayIcon: false,
            ),
          ),
          const SizedBox(width: FMSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FMTypography.authorName,
                ),
                Text(
                  subtitle ?? request.statusText,
                  style: FMTypography.caption.copyWith(
                    color: context.colors.secondaryLabel,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.secondaryLabel),
        ],
      ),
    ),
  );
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  static const _steps = [
    (Icons.video_call, '내 영상 올리기', '1분 이내 영상을 올리면 두 명이 피드백해줘요.'),
    (Icons.forum, '다른 사람 도와주기', '대기 중인 영상에 피드백을 남기며 서로 도와요.'),
    (Icons.manage_search, '피드백 확인하기', '서로 다른 두 명의 시선으로 약점을 콕 짚어줘요.'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const FMSectionHeader('이렇게 이용해요'),
      FMCard(
        child: Column(
          children: [
            for (final (icon, title, detail) in _steps)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon, color: context.colors.accent),
                title: Text(title, style: FMTypography.authorName),
                subtitle: Text(detail, style: FMTypography.caption),
              ),
          ],
        ),
      ),
    ],
  );
}
