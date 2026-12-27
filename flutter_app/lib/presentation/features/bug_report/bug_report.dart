import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../../domain/entities/user.dart';
import '../../app/session_cubit.dart';
import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';
import '../../services/device_services.dart';
import '../settings/settings_view.dart';

/// 가속도 표본에서 흔들기를 판정한다.
class ShakeRecognizer {
  static const threshold = 2.3;
  static const requiredPeaks = 2;
  static const window = Duration(milliseconds: 450);
  static const cooldown = Duration(milliseconds: 1500);

  DateTime? _firstPeak;
  DateTime? _lastShake;
  var _peaks = 0;

  /// [magnitude]는 중력을 뺀 가속도(g). 흔들기가 완성되면 true.
  bool add(double magnitude, DateTime now) {
    if (magnitude < threshold) return false;
    if (_lastShake case final last? when now.difference(last) < cooldown) {
      return false;
    }
    if (_firstPeak case final first? when now.difference(first) <= window) {
      _peaks++;
    } else {
      _firstPeak = now;
      _peaks = 1;
    }
    if (_peaks < requiredPeaks) return false;
    _peaks = 0;
    _firstPeak = null;
    _lastShake = now;
    return true;
  }
}

/// 앱 전체를 감싸 흔들기를 감지하고, 그 순간의 화면을 첨부해 버그 신고를 연다.
class ShakeToReport extends StatefulWidget {
  const ShakeToReport({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<ShakeToReport> createState() => _ShakeToReportState();
}

class _ShakeToReportState extends State<ShakeToReport> {
  static const _gravity = 9.80665;

  final _boundary = GlobalKey();
  final _recognizer = ShakeRecognizer();
  StreamSubscription<UserAccelerometerEvent>? _subscription;
  late final AppLifecycleListener _lifecycle;
  var _isReporting = false;

  @override
  void initState() {
    super.initState();
    _start();
    // 백그라운드에서는 센서를 끈다
    _lifecycle = AppLifecycleListener(
      onPause: () => _subscription?.pause(),
      onResume: () => _subscription?.resume(),
    );
  }

  void _start() {
    _subscription =
        userAccelerometerEventStream(
          samplingPeriod: const Duration(milliseconds: 50),
        ).listen((event) {
          final magnitude =
              Offset(Offset(event.x, event.y).distance, event.z).distance /
              _gravity;
          if (_recognizer.add(magnitude, DateTime.now())) unawaited(_report());
        }, onError: (Object _) {}); // 가속도 센서가 없는 기기
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _report() async {
    final navigator = widget.navigatorKey.currentState;
    if (_isReporting || navigator == null) return;
    _isReporting = true;
    try {
      final screenshot = await _capture();
      final details = await DeviceDetails.load();
      await navigator.push(
        BugReportPage.route(screenshot: screenshot, details: details),
      );
    } finally {
      _isReporting = false;
    }
  }

  Future<File?> _capture() async {
    try {
      final boundary =
          _boundary.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      final image = await boundary?.toImage(pixelRatio: 2);
      final bytes = await image?.toByteData(format: ui.ImageByteFormat.png);
      image?.dispose();
      if (bytes == null) return null;
      final directory = await getTemporaryDirectory();
      return await File('${directory.path}/flymate-bug-screenshot.png')
          .writeAsBytes(bytes.buffer.asUint8List());
    } catch (_) {
      return null; // 첨부 없이도 신고할 수 있다
    }
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(key: _boundary, child: widget.child);
}

String bugReportMailBody({
  required String detail,
  required DeviceDetails details,
  required User? user,
}) =>
    '''
안녕하세요. FlyMate 이용 중 발견한 문제를 신고합니다.

문제 내용:
$detail

--------------------
아래 정보는 문제 확인을 위해 자동으로 입력되었어요.
앱 버전: ${details.appVersion}
기기: ${details.device}
회원 ID: ${user?.id ?? '로그인하지 않음'}
계정: ${user?.displayEmail ?? '로그인하지 않음'}
''';

class BugReportPage extends StatefulWidget {
  const BugReportPage({
    super.key,
    required this.screenshot,
    required this.details,
  });

  static Route<void> route({
    required File? screenshot,
    required DeviceDetails details,
  }) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BugReportPage(screenshot: screenshot, details: details),
  );

  final File? screenshot;
  final DeviceDetails details;

  @override
  State<BugReportPage> createState() => _BugReportPageState();
}

class _BugReportPageState extends State<BugReportPage> {
  late var _screenshot = widget.screenshot;
  var _detail = '';

  @override
  void initState() {
    super.initState();
    // 같은 경로에 다시 저장하므로 이전 신고의 스크린샷이 메모리에 남아 있으면 안 된다
    if (_screenshot case final file?) unawaited(FileImage(file).evict());
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<SessionCubit>().state;
    final caption = FMTypography.caption.copyWith(
      color: context.colors.secondaryLabel,
    );
    return TrackedScreen(
      name: Screens.bugReport,
      child: FMFormScaffold(
        title: '버그 신고',
        bottom: FMButton(
          title: '메일로 신고하기',
          onPressed: _detail.isBlank ? null : () => _send(user),
        ),
        children: [
          Text(
            '불편을 겪은 상황과 기대했던 동작을 알려주세요. 면접 영상은 자동으로 첨부되지 않습니다.',
            style: FMTypography.callout,
          ),
          FMFormCard(
            title: '문제 내용',
            children: [
              FMTextField(
                title: '문제 내용',
                placeholder: '어떤 문제가 있었나요?',
                minLines: 5,
                maxLines: 10,
                maxLength: AppConstants.maxBugReportLength,
                onChanged: (value) => setState(() => _detail = value),
              ),
            ],
          ),
          FMFormCard(
            title: '화면 첨부',
            children: [
              if (_screenshot case final file?) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: Image.file(file, semanticLabel: '버그가 발생한 화면 스크린샷'),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.destructive,
                  ),
                  onPressed: () => setState(() => _screenshot = null),
                  child: const Text('스크린샷 첨부하지 않기'),
                ),
              ] else
                Text('첨부할 스크린샷이 없어요', style: FMTypography.feedBody),
              Text('개인정보가 보인다면 전송 전에 스크린샷을 제거해 주세요.', style: caption),
            ],
          ),
          FMFormCard(
            title: '자동 포함 정보',
            children: [
              for (final (label, value) in [
                ('앱 버전', widget.details.appVersion),
                ('기기', widget.details.device),
                ('계정', user?.displayEmail ?? '로그인하지 않음'),
              ])
                Row(
                  children: [
                    Text(label, style: FMTypography.feedBody),
                    const SizedBox(width: FMSpacing.sm),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: caption,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _send(User? user) async {
    final isOpened = await context.read<SupportMail>().compose(
      subject: '[FlyMate 버그 신고] ${widget.details.appVersion}',
      body: bugReportMailBody(
        detail: _detail.trim(),
        details: widget.details,
        user: user,
      ),
      attachmentPath: _screenshot?.path,
    );
    if (!mounted) return;
    isOpened ? Navigator.pop(context) : await showMailUnavailable(context);
  }
}
