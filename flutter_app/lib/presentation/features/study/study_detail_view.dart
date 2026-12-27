import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/notification.dart';
import '../../../domain/entities/study.dart';
import '../../../domain/entities/video.dart';
import '../../../domain/repositories/repositories.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../notification/notification_view.dart';
import '../video/video_feed_bloc.dart';
import '../video/video_feed_view.dart';
import '../video/video_upload_bloc.dart';
import '../video/video_upload_view.dart';
import 'member_views.dart';
import 'study_detail_bloc.dart';

/// 0=일 ~ 6=토. Postgres `EXTRACT(DOW)`와 같은 인코딩
const _weekdayNames = ['일', '월', '화', '수', '목', '금', '토'];

/// 초대 메시지. 링크가 차단된 메신저를 위해 코드도 함께 안내한다.
String inviteShareMessage(Study study) =>
    '✈️ FlyMate 스터디 \'${study.name}\'에 초대합니다!\n'
    '아래 링크를 탭하면 가입 신청 화면으로 바로 이동해요.\n'
    '${ServiceUrls.inviteLanding}?code=${study.inviteCode}\n\n'
    '초대 코드: ${study.inviteCode}';

class StudyDetailPage extends StatelessWidget {
  const StudyDetailPage({super.key});

  static Route<void> route(Study study) => MaterialPageRoute(
    builder: (_) => BlocProvider(
      create: (context) => StudyDetailBloc(
        study: study,
        currentUserId: context.currentUserId,
        studies: context.read<StudyRepository>(),
        videos: context.read<VideoRepository>(),
      )..add(const StudyDetailStarted()),
      child: const StudyDetailPage(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<StudyDetailBloc>();
    return TrackedScreen(
      name: Screens.studyDetail,
      child: BlocBuilder<StudyDetailBloc, StudyDetailState>(
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: Text(state.study.name),
            actions: [
              IconButton(
                tooltip: '영상 업로드',
                onPressed: () => _upload(context, state.study.id),
                icon: const Icon(Icons.video_call),
              ),
            ],
          ),
          body: LoadingStateView(
            state: state.videos,
            onRetry: () => bloc.add(const StudyDetailRefreshed()),
            builder: (_) => RefreshIndicator(
              onRefresh: () => bloc.refresh(StudyDetailRefreshed.new),
              child: _content(context, state),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, StudyDetailState state) {
    final videos = state.page.items;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(FMSpacing.md),
      // 헤더 1 + 영상 + (빈 상태 또는 다음 페이지)
      itemCount:
          1 + videos.length + (videos.isEmpty || state.page.hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: FMSpacing.md),
      itemBuilder: (context, index) {
        // 공지·초대·가입 대기는 영상 유무와 무관하게 항상 상단에 붙는다
        if (index == 0) return _StudyHeader(state);
        if (videos.isEmpty) {
          return FMEmptyState(
            icon: Icons.video_call,
            title: '아직 영상이 없습니다',
            description: '면접 연습 영상을 업로드해보세요.',
            actionTitle: '영상 업로드',
            onAction: () => _upload(context, state.study.id),
          );
        }
        if (index > videos.length) {
          return FMLoadMoreIndicator(
            key: ValueKey(videos.length),
            onVisible: () => context.read<StudyDetailBloc>().add(
              const MoreVideosRequested(),
            ),
          );
        }
        final video = videos[index - 1];
        return FMFeedCell(
          authorName: video.uploaderName,
          authorId: video.uploaderId,
          timeText: video.createdAt.relativeString,
          thumbnailUrl: video.thumbnailUrl,
          durationText: video.duration.minuteSecond,
          title: video.title,
          feedbackCount: video.feedbackCount,
          onTap: () => _openVideo(context, video),
        );
      },
    );
  }

  static Future<void> _upload(BuildContext context, String studyId) async {
    final bloc = context.read<StudyDetailBloc>();
    final didUpload = await Navigator.push(
      context,
      VideoUploadPage.route(StudyUpload(studyId)),
    );
    if ((didUpload ?? false) && !bloc.isClosed) {
      bloc.add(const StudyDetailRefreshed());
    }
  }

  static Future<void> _openVideo(BuildContext context, Video video) async {
    final bloc = context.read<StudyDetailBloc>();
    await Navigator.push(
      context,
      VideoFeedPage.route(
        scope: StudyFeed(video.studyId),
        initialVideoId: video.id,
      ),
    );
    // 삭제되거나 피드백 수가 바뀌었을 수 있다
    if (!bloc.isClosed) bloc.add(const StudyDetailRefreshed());
  }
}

class _StudyHeader extends StatelessWidget {
  const _StudyHeader(this.state);

  final StudyDetailState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final study = state.study;
    final bloc = context.read<StudyDetailBloc>();
    final notice = study.notice;
    // 회색 카드 위에 서는 칩은 흰 면으로 갈라 보인다
    final chipColor = WidgetStatePropertyAll(c.background);
    return Column(
      children: [
        if (notice != null && notice.isNotEmpty)
          _NoticeBanner(
            icon: Icons.campaign,
            text: notice,
            trailing: Icons.chevron_right,
            hint: bloc.isOwner ? '공지사항을 편집합니다' : '공지사항 전문을 봅니다',
            color: c.supportSurface,
            onTap: () => bloc.isOwner
                ? _showSheet(context, const _NoticeEditor())
                : showAnnouncement(context, _asAnnouncement(study, notice)),
          )
        else if (bloc.isOwner)
          _NoticeBanner(
            icon: Icons.campaign_outlined,
            text: '공지사항을 등록해보세요',
            trailing: Icons.add,
            hint: '공지사항을 작성합니다',
            color: c.secondaryBackground,
            onTap: () => _showSheet(context, const _NoticeEditor()),
          ),
        const SizedBox(height: FMSpacing.md),
        FMCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                study.description,
                style: FMTypography.body.copyWith(color: c.secondaryLabel),
              ),
              if (bloc.isOwner || _deadlineSummary(study) != null) ...[
                const Divider(height: FMSpacing.xl),
                InkWell(
                  onTap: bloc.isOwner
                      ? () => _showSheet(context, const _DeadlineEditor())
                      : null,
                  child: Row(
                    children: [
                      Icon(Icons.event, size: 18, color: c.supportAccent),
                      const SizedBox(width: FMSpacing.xs),
                      Expanded(
                        child: Text(
                          _deadlineSummary(study) ?? '마감 요일 설정',
                          style: FMTypography.caption,
                        ),
                      ),
                      if (bloc.isOwner)
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: c.secondaryLabel,
                        ),
                    ],
                  ),
                ),
              ],
              const Divider(height: FMSpacing.xl),
              Wrap(
                spacing: FMSpacing.xs,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.group),
                    color: chipColor,
                    label: Text('스터디원 ${study.memberCount}명'),
                    tooltip: '스터디원 목록을 엽니다',
                    onPressed: () => _pushAndRefresh(
                      context,
                      MemberManagementPage.route(study),
                    ),
                  ),
                  if (bloc.isOwner && state.pendingRequestCount > 0)
                    ActionChip(
                      avatar: Icon(Icons.hourglass_top, color: c.attention),
                      color: chipColor,
                      label: Text('대기 ${state.pendingRequestCount}명'),
                      tooltip: '가입 요청 관리 화면을 엽니다',
                      onPressed: () => _pushAndRefresh(
                        context,
                        JoinRequestsPage.route(study.id),
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.share),
                    color: chipColor,
                    label: const Text('초대 링크 공유'),
                    tooltip: '카카오톡·문자 등으로 초대 링크를 보냅니다',
                    onPressed: () => SharePlus.instance.share(
                      ShareParams(text: inviteShareMessage(study)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String? _deadlineSummary(Study study) {
    final parts = [
      if (study.videoDeadlineWeekday case final day?)
        '영상 ${_weekdayNames[day]}요일',
      if (study.feedbackDeadlineWeekday case final day?)
        '피드백 ${_weekdayNames[day]}요일',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// 알림 목록의 공지와 같은 시트를 쓰기 위한 표시용 모델
  static AppNotification _asAnnouncement(Study study, String notice) =>
      AppNotification(
        id: study.id,
        recipientId: study.ownerId,
        type: NotificationType.announcement,
        title: '${study.name} 공지',
        body: notice,
        studyId: study.id,
        isRead: true,
        createdAt: study.noticeUpdatedAt ?? DateTime.now(),
      );

  static Future<void> _pushAndRefresh(
    BuildContext context,
    Route<void> route,
  ) async {
    final bloc = context.read<StudyDetailBloc>();
    await Navigator.push(context, route);
    if (!bloc.isClosed) bloc.add(const StudyDetailRefreshed());
  }

  static Future<void> _showSheet(BuildContext context, Widget sheet) {
    final bloc = context.read<StudyDetailBloc>()
      ..add(const StudyEditorOpened());
    return showFMSheet<void>(
      context,
      builder: (_) => BlocProvider.value(value: bloc, child: sheet),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.text,
    required this.trailing,
    required this.hint,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final IconData trailing;
  final String hint;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      hint: hint,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(FMRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(FMSpacing.sm),
            child: Row(
              children: [
                Icon(icon, color: c.accent, size: FMSizing.iconMd),
                const SizedBox(width: FMSpacing.xs),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FMTypography.callout,
                  ),
                ),
                Icon(trailing, size: 18, color: c.secondaryLabel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 저장이 끝나면 닫히는 편집 시트의 공통 틀
class _EditorSheet extends StatelessWidget {
  const _EditorSheet({
    required this.title,
    required this.saveTitle,
    required this.onSave,
    required this.children,
  });

  final String title;
  final String saveTitle;
  final VoidCallback? onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<StudyDetailBloc, StudyDetailState>(
        listenWhen: (previous, current) => previous.saving != current.saving,
        listener: (context, state) {
          if (state.saving is Loaded<void>) Navigator.pop(context);
        },
        builder: (context, state) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            FMSpacing.md,
            0,
            FMSpacing.md,
            FMSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: FMTypography.largeTitle),
              const SizedBox(height: FMSpacing.md),
              ...children,
              if (state.saving case Failed(:final error)) ...[
                const SizedBox(height: FMSpacing.sm),
                FMErrorCard(error.message),
              ],
              const SizedBox(height: FMSpacing.lg),
              FMButton(
                title: saveTitle,
                isLoading: state.saving.isLoading,
                onPressed: onSave,
              ),
            ],
          ),
        ),
      );
}

class _NoticeEditor extends StatefulWidget {
  const _NoticeEditor();

  @override
  State<_NoticeEditor> createState() => _NoticeEditorState();
}

class _NoticeEditorState extends State<_NoticeEditor> {
  late final _bloc = context.read<StudyDetailBloc>();
  late var _text = _bloc.state.study.notice ?? '';

  @override
  Widget build(BuildContext context) => _EditorSheet(
    title: '공지사항 편집',
    saveTitle: '공지사항 저장',
    onSave: _text.isBlank ? null : () => _bloc.add(NoticeSaved(_text)),
    children: [
      FMTextField(
        title: '공지사항은 스터디 화면 상단에 모든 멤버에게 표시됩니다.',
        placeholder: '예: 이번 주 스터디 일정과 준비물을 안내해 주세요.',
        initialValue: _text,
        minLines: 6,
        maxLines: 12,
        onChanged: (value) => setState(() => _text = value),
      ),
      if (_bloc.state.study.notice != null)
        FMButton(
          title: '공지사항 삭제',
          icon: Icons.delete,
          style: FMButtonStyle.text,
          onPressed: () async {
            if (await showConfirmDialog(
              context,
              title: '공지사항을 삭제할까요?',
              message: '삭제한 공지사항은 다시 복구할 수 없습니다.',
              confirmTitle: '공지사항 삭제',
              isDestructive: true,
            )) {
              _bloc.add(const NoticeSaved(null));
            }
          },
        ),
    ],
  );
}

class _DeadlineEditor extends StatefulWidget {
  const _DeadlineEditor();

  @override
  State<_DeadlineEditor> createState() => _DeadlineEditorState();
}

class _DeadlineEditorState extends State<_DeadlineEditor> {
  late final _bloc = context.read<StudyDetailBloc>();
  late var _video = _bloc.state.study.videoDeadlineWeekday;
  late var _feedback = _bloc.state.study.feedbackDeadlineWeekday;

  static String _description(int? weekday, String pending) => weekday == null
      ? '지금은 알림을 보내지 않아요. 요일을 정하면 그날 저녁 8시에 알려드려요.'
      : '매주 ${_weekdayNames[weekday]}요일 저녁 8시에 $pending 멤버에게만 알림이 갑니다.';

  @override
  Widget build(BuildContext context) => _EditorSheet(
    title: '마감 요일',
    saveTitle: '저장',
    onSave: () => _bloc.add(
      DeadlinesSaved(videoWeekday: _video, feedbackWeekday: _feedback),
    ),
    children: [
      _picker(
        '영상 마감 요일',
        _description(_video, '영상을 아직 안 올린'),
        _video,
        (value) => setState(() => _video = value),
      ),
      const SizedBox(height: FMSpacing.md),
      _picker(
        '피드백 마감 요일',
        _description(_feedback, '피드백을 아직 안 남긴'),
        _feedback,
        (value) => setState(() => _feedback = value),
      ),
    ],
  );

  Widget _picker(
    String title,
    String description,
    int? value,
    ValueChanged<int?> onChanged,
  ) => FMCard(
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: FMTypography.headline),
              const SizedBox(height: FMSpacing.xxs),
              Text(
                description,
                style: FMTypography.caption.copyWith(
                  color: context.colors.secondaryLabel,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: FMSpacing.sm),
        DropdownButton<int?>(
          value: value,
          underline: const SizedBox.shrink(),
          onChanged: onChanged,
          items: [
            const DropdownMenuItem(child: Text('안 함')),
            for (final (index, name) in _weekdayNames.indexed)
              DropdownMenuItem(value: index, child: Text('$name요일')),
          ],
        ),
      ],
    ),
  );
}
