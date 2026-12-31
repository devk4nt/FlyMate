import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flymate/main.dart' as app;
import 'package:integration_test/integration_test.dart';

/// 실제 기기에서 네이티브 플러그인까지 초기화되어 로그인 화면이 뜨는지 확인한다.
/// `config/ci.json`(가짜 자격 증명)으로 실행한다.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('첫 실행에서 로그인 화면까지 도달한다', (tester) async {
    await app.main();
    final kakao = find.textContaining('카카오');
    for (var i = 0; i < 100 && kakao.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(kakao, findsWidgets);
    expect(find.textContaining('Apple'), findsWidgets);

    // 네이티브 채널이 등록되어 있어야 한다 (없으면 MissingPluginException)
    const protection = MethodChannel('com.flymate.app/screen_protection');
    await protection.invokeMethod<void>('setSecure', true);
    await protection.invokeMethod<void>('setSecure', false);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      const reminders = MethodChannel('com.flymate.app/legacy_smile_reminders');
      await reminders.invokeMethod<void>('cancel');
    }
    expect(tester.takeException(), null);
  });
}
