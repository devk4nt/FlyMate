import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions.dart';
import '../../../domain/entities/notification.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import 'notification_bloc.dart';

/// 알림 목록 화면. 공지가 아닌 알림을 탭하면 [onOpen]으로 이동을 위임한다.
class NotificationListView extends StatelessWidget {
  const NotificationListView({super.key, required this.onOpen});

  final ValueChanged<AppNotification> onOpen;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<NotificationBloc>();
    return TrackedScreen(
      name: Screens.notificationList,
      child: BlocBuilder<NotificationBloc, NotificationState>(
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: const Text('알림'),
            actions: [
              if (state.hasUnread)
                TextButton(
                  onPressed: () => bloc.add(const AllNotificationsRead()),
                  child: const Text('모두 읽음', semanticsLabel: '모든 알림을 읽음 처리'),
                ),
            ],
          ),
          body: LoadingStateView(
            state: state.loading,
            onRetry: () => bloc.add(const NotificationsRefreshed()),
            builder: (_) => RefreshIndicator(
              onRefresh: () => bloc.refresh(NotificationsRefreshed.new),
              child: _content(context, state),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, NotificationState state) {
    final items = state.page.items;
    if (items.isEmpty) {
      return const FMScrollableFill(
        child: FMEmptyState(
          icon: Icons.notifications_off,
          title: '알림이 없습니다',
          description: '피드백을 받거나 태그되면 알림이 표시됩니다.',
        ),
      );
    }
    final bloc = context.read<NotificationBloc>();
    return ListView.separated(
      itemCount: items.length + (state.page.hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 48),
      itemBuilder: (context, index) {
        if (index == items.length) {
          return FMLoadMoreIndicator(
            key: ValueKey(items.length),
            onVisible: () => bloc.add(const MoreNotificationsRequested()),
          );
        }
        final notification = items[index];
        return _NotificationRow(
          notification: notification,
          onTap: () {
            bloc.add(NotificationRead(notification));
            if (notification.type == NotificationType.announcement) {
              showAnnouncement(context, notification);
            } else {
              onOpen(notification);
            }
          },
        );
      },
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  static IconData _icon(NotificationType type) => switch (type) {
    .feedbackOnMyVideo => Icons.chat_bubble,
    .mentionedInFeedback ||
    .mentionedInFeedbackComment => Icons.alternate_email,
    .replyOnMyFeedback => Icons.reply,
    .announcement => Icons.campaign,
    .quickFeedbackReceived => Icons.favorite,
    .quickFeedbackRequest => Icons.bolt,
    .recruitPost => Icons.group_add,
    .joinRequest => Icons.person_search,
    .joinRequestApproved => Icons.how_to_reg,
    .joinRequestRejected => Icons.person_off,
    .newVideoInStudy => Icons.video_call,
    .feedbackReminder => Icons.alarm,
    .feedbackAcknowledged => Icons.check_circle,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      hint: notification.isRead ? null : '읽지 않은 알림',
      child: Material(
        color: notification.isRead ? Colors.transparent : c.supportSurface,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: FMSpacing.md,
              vertical: FMSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _icon(notification.type),
                  size: FMSizing.iconMd,
                  color: c.supportAccent,
                ),
                const SizedBox(width: FMSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FMTypography.headline.copyWith(
                          color: c.brandTitle,
                        ),
                      ),
                      const SizedBox(height: FMSpacing.xxs),
                      Text(
                        notification.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: FMTypography.callout.copyWith(
                          color: c.secondaryLabel,
                        ),
                      ),
                      const SizedBox(height: FMSpacing.xxs),
                      Text(
                        notification.createdAt.relativeString,
                        style: FMTypography.caption.copyWith(
                          color: c.secondaryLabel,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!notification.isRead)
                  CircleAvatar(radius: 4, backgroundColor: c.primaryAction),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 공지 전문 시트. 앱 공지와 스터디 공지가 같은 화면을 쓴다.
Future<void> showAnnouncement(
  BuildContext context,
  AppNotification notification,
) => showFMSheet<void>(
  context,
  builder: (context) => TrackedScreen(
    name: Screens.announcementDetail,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: MediaQuery.sizeOf(context).height * 0.45,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: FMSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.campaign,
                    size: 32,
                    color: context.colors.primaryAction,
                  ),
                  const SizedBox(height: FMSpacing.sm),
                  Text(notification.title, style: FMTypography.title),
                  const SizedBox(height: FMSpacing.xs),
                  Text(
                    notification.createdAt.relativeString,
                    style: FMTypography.caption.copyWith(
                      color: context.colors.secondaryLabel,
                    ),
                  ),
                  const SizedBox(height: FMSpacing.lg),
                  SelectableText(notification.body, style: FMTypography.body),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(FMSpacing.lg),
            child: FMButton(
              title: '확인',
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    ),
  ),
);
