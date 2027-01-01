import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

/// 화면 캡처 보호. Android는 FLAG_SECURE로 캡처·녹화를 막고,
/// iOS는 스크린샷에서 화면을 빼고, 녹화가 감지되면 [SecureScreen]이 영상을 가린다.
class ScreenProtection {
  ScreenProtection._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'captureChanged') {
        isCaptured.value = call.arguments as bool;
      }
    });
  }

  static final instance = ScreenProtection._();
  static const _channel = MethodChannel('com.flymate.app/screen_protection');

  final isCaptured = ValueNotifier(false);

  /// 영상 화면이 겹쳐 열릴 수 있어(피드 → 상세) 마지막 화면이 닫힐 때만 해제한다.
  var _holders = 0;

  void acquire() {
    if (_holders++ == 0) _setSecure(true);
  }

  void release() {
    if (--_holders == 0) _setSecure(false);
  }

  Future<void> _setSecure(bool secure) async {
    try {
      await _channel.invokeMethod<void>('setSecure', secure);
    } on MissingPluginException {
      // 테스트 환경에는 네이티브 구현이 없다
    }
  }
}

/// 자식이 화면에 있는 동안 캡처를 차단한다.
class SecureScreen extends StatefulWidget {
  const SecureScreen({super.key, required this.child});

  final Widget child;

  @override
  State<SecureScreen> createState() => _SecureScreenState();
}

class _SecureScreenState extends State<SecureScreen> {
  @override
  void initState() {
    super.initState();
    ScreenProtection.instance.acquire();
  }

  @override
  void dispose() {
    ScreenProtection.instance.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ScreenProtection.instance.isCaptured,
    child: widget.child,
    builder: (context, isCaptured, child) => Stack(
      fit: StackFit.passthrough,
      children: [
        child!,
        if (isCaptured)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.visibility_off,
                    size: 40,
                    color: Colors.white60,
                  ),
                  const SizedBox(height: FMSpacing.md),
                  Text(
                    '화면 녹화 중에는\n영상을 볼 수 없습니다',
                    textAlign: TextAlign.center,
                    style: FMTypography.headline.copyWith(
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
