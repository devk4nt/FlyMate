import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/app_constants.dart';
import '../../../core/app_error.dart';
import '../../../core/loading_state.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/repositories/repositories.dart';
import '../../common/ui.dart';
import '../../services/analytics.dart';
import '../../services/device_services.dart';
import '../../services/notifications_service.dart';
import '../../services/push_registration.dart';
import '../../services/social_sign_in.dart';

sealed class SettingsEvent {
  const SettingsEvent();
}

/// 화면에 들어오거나 시스템 설정에서 돌아왔다.
final class SettingsStarted extends SettingsEvent {
  const SettingsStarted();
}

final class PushToggled extends SettingsEvent {
  const PushToggled({required this.isEnabled});
  final bool isEnabled;
}

final class SmileReminderToggled extends SettingsEvent {
  const SmileReminderToggled({required this.isEnabled});
  final bool isEnabled;
}

final class SmileReminderTimeChanged extends SettingsEvent {
  const SmileReminderTimeChanged(this.minutes);
  final int minutes;
}

final class ImageCacheCleared extends SettingsEvent {
  const ImageCacheCleared();
}

final class SignOutConfirmed extends SettingsEvent {
  const SignOutConfirmed();
}

final class AccountDeletionConfirmed extends SettingsEvent {
  const AccountDeletionConfirmed(this.provider);
  final AuthProvider provider;
}

/// 알림 권한이 꺼져 있어 시스템 설정으로 보내야 한다는 신호 (인스턴스로 비교)
class PermissionPrompt {
  PermissionPrompt();
}

class SettingsState extends Equatable {
  const SettingsState({
    this.isPushEnabled = true,
    this.isReminderEnabled = false,
    this.reminderMinutes = PracticeMirrorConstants.reminderDefaultMinutes,
    this.cacheSize = const Idle(),
    this.isProcessing = false,
    this.permissionPrompt,
    this.message,
  });

  final bool isPushEnabled;
  final bool isReminderEnabled;

  /// 알림 시간 (자정 기준 분)
  final int reminderMinutes;
  final LoadingState<int> cacheSize;

  /// 로그아웃·탈퇴 처리 중
  final bool isProcessing;
  final PermissionPrompt? permissionPrompt;
  final UserMessage? message;

  SettingsState copyWith({
    bool? isPushEnabled,
    bool? isReminderEnabled,
    int? reminderMinutes,
    LoadingState<int>? cacheSize,
    bool? isProcessing,
    PermissionPrompt? permissionPrompt,
    UserMessage? message,
  }) => SettingsState(
    isPushEnabled: isPushEnabled ?? this.isPushEnabled,
    isReminderEnabled: isReminderEnabled ?? this.isReminderEnabled,
    reminderMinutes: reminderMinutes ?? this.reminderMinutes,
    cacheSize: cacheSize ?? this.cacheSize,
    isProcessing: isProcessing ?? this.isProcessing,
    permissionPrompt: permissionPrompt ?? this.permissionPrompt,
    message: message ?? this.message,
  );

  @override
  List<Object?> get props => [
    isPushEnabled,
    isReminderEnabled,
    reminderMinutes,
    cacheSize,
    isProcessing,
    permissionPrompt,
    message,
  ];
}

class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  SettingsBloc({
    required this._auth,
    required this._users,
    required this._push,
    required this._registration,
    required this._notifications,
    required this._socialSignIn,
    required this._preferences,
    required this._imageCache,
    required this._analytics,
  }) : super(const SettingsState()) {
    on<SettingsStarted>(_onStarted);
    on<PushToggled>(_onPushToggled);
    on<SmileReminderToggled>(_onReminderToggled);
    on<SmileReminderTimeChanged>(_onReminderTimeChanged);
    on<ImageCacheCleared>(_onCacheCleared);
    on<SignOutConfirmed>(_onSignOutConfirmed);
    on<AccountDeletionConfirmed>(_onDeletionConfirmed);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final PushService _push;
  final PushRegistration _registration;
  final LocalNotifications _notifications;
  final SocialSignIn _socialSignIn;
  final SharedPreferencesAsync _preferences;
  final ImageDiskCache _imageCache;
  final Analytics _analytics;

  Future<void> _onStarted(
    SettingsStarted event,
    Emitter<SettingsState> emit,
  ) async {
    final isEnabled = await _preferences.getBool(
      PreferenceKeys.reminderEnabled,
    );
    final stored = await _preferences.getInt(
      PreferenceKeys.reminderMinutesPlusOne,
    );
    emit(
      state.copyWith(
        isReminderEnabled: isEnabled ?? false,
        reminderMinutes: (stored ?? 0) > 0 ? stored! - 1 : null,
      ),
    );
    // 서버의 알림 설정은 쓰기 전용이라, 권한이 꺼져 있을 때만 끈 상태로 맞춘다
    if (!await _push.isPermissionGranted()) {
      emit(state.copyWith(isPushEnabled: false));
    }
    await _loadCacheSize(emit);
  }

  Future<void> _loadCacheSize(Emitter<SettingsState> emit) async {
    try {
      final size = await _imageCache.sizeInBytes();
      emit(state.copyWith(cacheSize: Loaded(size)));
    } catch (e) {
      emit(state.copyWith(cacheSize: Failed(AppError.from(e))));
    }
  }

  Future<void> _onPushToggled(
    PushToggled event,
    Emitter<SettingsState> emit,
  ) async {
    if (event.isEnabled && !await _push.isPermissionGranted()) {
      // 이미 거부한 권한은 시스템이 다시 묻지 않으므로 설정으로 안내한다
      if (!await _push.requestPermission()) {
        emit(state.copyWith(permissionPrompt: PermissionPrompt()));
        return;
      }
      await _registration.register();
    }
    final previous = state.isPushEnabled;
    emit(state.copyWith(isPushEnabled: event.isEnabled));
    try {
      await _users.updateNotificationSettings(enabled: event.isEnabled);
    } catch (e) {
      emit(
        state.copyWith(
          isPushEnabled: previous,
          message: UserMessage.error(AppError.from(e)),
        ),
      );
    }
  }

  Future<void> _onReminderToggled(
    SmileReminderToggled event,
    Emitter<SettingsState> emit,
  ) async {
    if (!event.isEnabled) {
      emit(state.copyWith(isReminderEnabled: false));
      await _preferences.setBool(PreferenceKeys.reminderEnabled, false);
      await _notifications.cancelSmileReminders();
      return;
    }
    if (!await _notifications.requestPermission()) {
      emit(state.copyWith(permissionPrompt: PermissionPrompt()));
      return;
    }
    emit(state.copyWith(isReminderEnabled: true));
    _analytics.track(AnalyticsEvents.smileReminderEnabled, {
      'minutes_from_midnight': '${state.reminderMinutes}',
    });
    await _preferences.setBool(PreferenceKeys.reminderEnabled, true);
    await _scheduleReminders();
  }

  Future<void> _onReminderTimeChanged(
    SmileReminderTimeChanged event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(reminderMinutes: event.minutes));
    await _scheduleReminders();
  }

  Future<void> _scheduleReminders() async {
    // 0은 "저장된 값 없음"과 구분되지 않아 1을 더해 저장한다 (iOS 앱과 같은 형식)
    await _preferences.setInt(
      PreferenceKeys.reminderMinutesPlusOne,
      state.reminderMinutes + 1,
    );
    if (!state.isReminderEnabled) return;
    final recent =
        await _preferences.getInt(
          PreferenceKeys.recentSmileRatioPercentPlusOne,
        ) ??
        0;
    await _notifications.rescheduleSmileReminders(
      minutesFromMidnight: state.reminderMinutes,
      recentSmileRatioPercent: recent > 0 ? recent - 1 : null,
    );
  }

  Future<void> _onCacheCleared(
    ImageCacheCleared event,
    Emitter<SettingsState> emit,
  ) async {
    if (state.cacheSize.isLoading) return;
    emit(state.copyWith(cacheSize: const Loading()));
    await _imageCache.clear();
    await _loadCacheSize(emit);
  }

  /// 성공하면 인증 상태가 바뀌면서 AppBloc이 로그인 화면으로 옮긴다.
  Future<void> _onSignOutConfirmed(
    SignOutConfirmed event,
    Emitter<SettingsState> emit,
  ) => _endSession(emit, () async {
    await _registration.unregister();
    await _auth.signOut();
  });

  Future<void> _onDeletionConfirmed(
    AccountDeletionConfirmed event,
    Emitter<SettingsState> emit,
  ) => _endSession(emit, () async {
    // Apple 계정은 재인증해 받은 코드로 서버가 Apple 토큰을 해지한다 (App Store 심사 요구사항)
    final code = event.provider == AuthProvider.apple
        ? (await _socialSignIn.apple()).authorizationCode
        : null;
    await _auth.deleteAccount(appleAuthorizationCode: code);
  });

  Future<void> _endSession(
    Emitter<SettingsState> emit,
    Future<void> Function() action,
  ) async {
    if (state.isProcessing) return;
    emit(state.copyWith(isProcessing: true));
    try {
      await action();
    } on SignInCanceled {
      // 재인증 취소 = 탈퇴 취소
    } catch (e) {
      emit(state.copyWith(message: UserMessage.error(AppError.from(e))));
    }
    emit(state.copyWith(isProcessing: false));
  }
}
