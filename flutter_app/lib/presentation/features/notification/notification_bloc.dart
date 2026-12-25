import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/notification.dart';
import '../../../domain/repositories/repositories.dart';

sealed class NotificationEvent {
  const NotificationEvent();
}

/// 로그인 직후: 안 읽은 개수를 조회하고 실시간 수신을 시작한다.
final class NotificationsStarted extends NotificationEvent {
  const NotificationsStarted();
}

/// 알림 목록을 연다 — 최초 1회만 조회한다.
final class NotificationsOpened extends NotificationEvent {
  const NotificationsOpened();
}

final class NotificationsRefreshed extends NotificationEvent {
  const NotificationsRefreshed([this.done]);
  final Completer<void>? done;
}

final class MoreNotificationsRequested extends NotificationEvent {
  const MoreNotificationsRequested();
}

final class NotificationRead extends NotificationEvent {
  const NotificationRead(this.notification);
  final AppNotification notification;
}

final class AllNotificationsRead extends NotificationEvent {
  const AllNotificationsRead();
}

final class UnreadCountRefreshed extends NotificationEvent {
  const UnreadCountRefreshed();
}

class NotificationState extends Equatable {
  const NotificationState({
    this.loading = const Idle(),
    this.page = const PaginatedState(),
    this.unreadCount = 0,
    this.latest,
  });

  final LoadingState<void> loading;
  final PaginatedState<AppNotification> page;
  final int unreadCount;

  /// 실시간으로 방금 받은 알림 — 가입 승인/거절을 스터디 목록에 반영할 때 쓴다.
  final AppNotification? latest;

  bool get hasUnread => page.items.any((n) => !n.isRead);

  NotificationState copyWith({
    LoadingState<void>? loading,
    PaginatedState<AppNotification>? page,
    int? unreadCount,
    AppNotification? latest,
  }) => NotificationState(
    loading: loading ?? this.loading,
    page: page ?? this.page,
    unreadCount: unreadCount ?? this.unreadCount,
    latest: latest ?? this.latest,
  );

  @override
  List<Object?> get props => [loading, page, unreadCount, latest];
}

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  NotificationBloc({required this._repository, required this._userId})
    : super(const NotificationState()) {
    on<NotificationsStarted>(_onStarted);
    on<NotificationsOpened>((_, emit) async {
      if (state.loading is Idle<void>) await _load(emit);
    });
    on<NotificationsRefreshed>(
      (event, emit) => _load(emit).whenComplete(() => event.done?.complete()),
    );
    on<MoreNotificationsRequested>(_onMoreRequested);
    on<NotificationRead>(_onRead);
    on<AllNotificationsRead>(_onAllRead);
    on<UnreadCountRefreshed>((_, emit) => _refreshUnreadCount(emit));
  }

  final NotificationRepository _repository;
  final String _userId;

  Future<void> _onStarted(
    NotificationsStarted event,
    Emitter<NotificationState> emit,
  ) => Future.wait([
    _refreshUnreadCount(emit),
    emit.onEach(
      _repository.observeNotifications(_userId),
      onData: (notification) => emit(
        state.copyWith(
          unreadCount: state.unreadCount + 1,
          page: state.page.copyWith(items: [notification, ...state.page.items]),
          latest: notification,
        ),
      ),
    ),
  ]);

  Future<void> _refreshUnreadCount(Emitter<NotificationState> emit) async {
    try {
      final count = await _repository.fetchUnreadCount(_userId);
      emit(state.copyWith(unreadCount: count));
    } catch (_) {
      // 배지 숫자는 부가 정보 — 실패하면 기존 값을 유지한다
    }
  }

  Future<void> _load(Emitter<NotificationState> emit) async {
    if (state.loading is! Loaded<void>) {
      emit(state.copyWith(loading: const Loading()));
    }
    try {
      final items = await _repository.fetchNotifications(_userId);
      emit(
        state.copyWith(
          loading: const Loaded(null),
          page: PaginatedState.first(items, (n) => n.createdAt),
        ),
      );
    } catch (e) {
      emit(state.copyWith(loading: Failed(AppError.from(e))));
    }
  }

  Future<void> _onMoreRequested(
    MoreNotificationsRequested event,
    Emitter<NotificationState> emit,
  ) async {
    if (!state.page.canLoadMore) return;
    emit(state.copyWith(page: state.page.copyWith(isLoadingMore: true)));
    try {
      final items = await _repository.fetchNotifications(
        _userId,
        cursor: state.page.cursor,
      );
      emit(
        state.copyWith(page: state.page.appending(items, (n) => n.createdAt)),
      );
    } catch (_) {
      emit(state.copyWith(page: state.page.copyWith(isLoadingMore: false)));
    }
  }

  Future<void> _onRead(
    NotificationRead event,
    Emitter<NotificationState> emit,
  ) async {
    if (event.notification.isRead) return;
    // 먼저 읽음으로 바꾸고, 실패하면 되돌린다
    _setRead(emit, event.notification.id, isRead: true, unreadDelta: -1);
    try {
      await _repository.markAsRead(event.notification.id);
    } catch (_) {
      _setRead(emit, event.notification.id, isRead: false, unreadDelta: 1);
    }
  }

  void _setRead(
    Emitter<NotificationState> emit,
    String id, {
    required bool isRead,
    required int unreadDelta,
  }) => emit(
    state.copyWith(
      unreadCount: (state.unreadCount + unreadDelta).clamp(0, 1 << 31),
      page: state.page.copyWith(
        items: [
          for (final n in state.page.items)
            n.id == id ? n.copyWith(isRead: isRead) : n,
        ],
      ),
    ),
  );

  Future<void> _onAllRead(
    AllNotificationsRead event,
    Emitter<NotificationState> emit,
  ) async {
    emit(
      state.copyWith(
        unreadCount: 0,
        page: state.page.copyWith(
          items: [for (final n in state.page.items) n.copyWith(isRead: true)],
        ),
      ),
    );
    try {
      await _repository.markAllAsRead(_userId);
    } catch (_) {
      // 일부만 반영됐을 수 있어 서버 상태를 다시 조회한다
      await Future.wait([_load(emit), _refreshUnreadCount(emit)]);
    }
  }
}
