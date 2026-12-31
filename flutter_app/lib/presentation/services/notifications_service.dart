import 'dart:async';
import 'dart:convert';

import 'package:async/async.dart' show StreamGroup;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 푸시 알림 추상화. Firebase 설정이 없는 빌드에서는 [NoopPushService]를 쓴다.
abstract interface class PushService {
  Future<bool> requestPermission();
  Future<bool> isPermissionGranted();
  Future<String?> token();
  Stream<String> get tokenRefreshes;

  /// 앱을 실행시켰거나 백그라운드에서 탭한 알림의 data 페이로드
  Stream<Map<String, dynamic>> get taps;
}

class NoopPushService implements PushService {
  const NoopPushService();

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> isPermissionGranted() async => false;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get tokenRefreshes => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get taps => const Stream.empty();
}

class FirebasePushService implements PushService {
  FirebasePushService(this._messaging, this._local);

  final FirebaseMessaging _messaging;
  final LocalNotifications _local;

  /// 앱을 보고 있을 때도 배너를 띄운다. Android는 FCM이 직접 표시하지 않아 로컬 알림으로 대신한다.
  Future<void> enableForegroundPresentation() async {
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    if (defaultTargetPlatform != TargetPlatform.android) return;
    FirebaseMessaging.onMessage.listen((message) {
      if (message.notification case final notification?) {
        unawaited(
          _local.showPush(
            title: notification.title ?? 'FlyMate',
            body: notification.body ?? '',
            data: message.data,
          ),
        );
      }
    });
  }

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return _isGranted(settings);
  }

  @override
  Future<bool> isPermissionGranted() async =>
      _isGranted(await _messaging.getNotificationSettings());

  static bool _isGranted(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized ||
      settings.authorizationStatus == AuthorizationStatus.provisional;

  @override
  Future<String?> token() async {
    try {
      // 서버(send-push-notification)가 FCM 토큰으로 발송하므로 FID 등록 방식으로 바꾸지 않는다
      // ignore: deprecated_member_use
      return await _messaging.getToken();
    } catch (e) {
      // iOS에서 APNs 토큰 도착 전이면 실패한다 — 이후 tokenRefreshes로 받는다
      debugPrint('FCM 토큰 조회 실패: $e');
      return null;
    }
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefreshes => _messaging.onTokenRefresh;

  @override
  Stream<Map<String, dynamic>> get taps => StreamGroup.merge([
    Stream.fromFuture(_messaging.getInitialMessage())
        .where((message) => message != null)
        .map((message) => message!.data),
    FirebaseMessaging.onMessageOpenedApp.map((message) => message.data),
    _local.taps,
  ]);
}

/// 로컬 알림: Android 포그라운드 푸시 표시와 '1일 1미소' 예약 알림.
class LocalNotifications {
  LocalNotifications([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// 서버가 보내는 푸시의 기본 채널 — AndroidManifest의 기본 채널 ID와 같아야 한다.
  static const _pushChannel = AndroidNotificationChannel(
    'flymate_default',
    '피드백·스터디 알림',
    description: '피드백, 멘션, 가입 신청 등 활동 알림',
    importance: Importance.high,
  );
  static const _smileChannel = AndroidNotificationChannel(
    'smile_reminder',
    '1일 1미소',
    description: '매일 정한 시간에 미소 연습을 알려드려요',
  );

  static const _smileIds = [0, 1, 2, 3, 4, 5, 6];
  static const _legacySmileReminders = MethodChannel(
    'com.flymate.app/legacy_smile_reminders',
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> initialize() async {
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (e) {
      debugPrint('시간대 조회 실패 — 서울 시간을 사용: $e');
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        // 권한은 온보딩에서 맥락을 설명한 뒤 요청한다
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: _onTapped,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch case NotificationAppLaunchDetails(
      didNotificationLaunchApp: true,
      :final notificationResponse?,
    )) {
      _onTapped(notificationResponse);
    }
    await _android?.createNotificationChannel(_pushChannel);
    await _android?.createNotificationChannel(_smileChannel);
  }

  // 구독 전에 도착한 탭(앱을 실행시킨 알림)은 구독할 때까지 보관된다
  final _taps = StreamController<Map<String, dynamic>>();

  /// 앱이 직접 표시한 푸시를 탭했을 때의 data 페이로드
  Stream<Map<String, dynamic>> get taps => _taps.stream;

  void _onTapped(NotificationResponse response) {
    // 미소 연습 알림에는 페이로드가 없다 — 앱만 연다
    if (response.payload case final payload? when payload.isNotEmpty) {
      _taps.add(jsonDecode(payload) as Map<String, dynamic>);
    }
  }

  Future<void> showPush({
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) => _plugin.show(
    // 미소 연습 알림 ID(0~6)와 겹치지 않게 한다
    id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 30) + 100,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _pushChannel.id,
        _pushChannel.name,
        channelDescription: _pushChannel.description,
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(body),
      ),
    ),
    payload: jsonEncode(data),
  );

  Future<bool> requestPermission() async {
    if (_android case final android?) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true) ??
        false;
  }

  /// 앞으로 7일치 알림을 재예약한다. 첫 알림은 최근 미소 유지율이 있으면 개인화한다.
  ///
  /// 일회성 7건만 예약하므로 앱을 7일간 열지 않으면 알림이 멈춘다 (의도된 안티스팸).
  Future<void> rescheduleSmileReminders({
    required int minutesFromMidnight,
    int? recentSmileRatioPercent,
  }) async {
    await cancelSmileReminders();
    final times = smileReminderTimes(
      tz.TZDateTime.now(tz.local),
      minutesFromMidnight,
    );
    for (final (index, time) in times.indexed) {
      await _plugin.zonedSchedule(
        id: _smileIds[index],
        scheduledDate: time,
        title: '오늘의 미소 연습 시간이에요 😊',
        body: index == 0 && recentSmileRatioPercent != null
            ? '최근 미소 유지율 $recentSmileRatioPercent%였어요. 오늘도 이어가볼까요?'
            : '거울 보며 1분, 오늘의 미소를 만들어보세요 ✈️',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _smileChannel.id,
            _smileChannel.name,
            channelDescription: _smileChannel.description,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        // 정확한 알람 권한 없이도 동작하는 모드 — 연습 알림에 분 단위 정확도는 필요 없다
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// 오늘부터 7일 중 아직 지나지 않은 알림 시각
  static List<tz.TZDateTime> smileReminderTimes(
    tz.TZDateTime now,
    int minutesFromMidnight,
  ) => [
    for (var day = 0; day < _smileIds.length; day++)
      tz.TZDateTime(
        now.location,
        now.year,
        now.month,
        now.day + day,
        minutesFromMidnight ~/ 60,
        minutesFromMidnight % 60,
      ),
  ].where((time) => time.isAfter(now)).toList();

  Future<void> cancelSmileReminders() async {
    for (final id in _smileIds) {
      await _plugin.cancel(id: id);
    }
    // iOS 1.x가 예약한 알림은 ID 형식이 달라 플러그인으로 지울 수 없다
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _legacySmileReminders.invokeMethod<void>('cancel');
    }
  }
}
