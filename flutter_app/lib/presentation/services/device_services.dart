import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_constants.dart';

/// 고객 지원 메일 작성 창을 연다.
class SupportMail {
  const SupportMail();

  /// 메일 앱을 열 수 없으면 false.
  Future<bool> compose({
    required String subject,
    required String body,
    String? attachmentPath,
  }) async {
    try {
      await FlutterEmailSender.send(
        Email(
          recipients: const [AppConstants.supportEmail],
          subject: subject,
          body: body,
          attachmentPaths: [?attachmentPath],
        ),
      );
      return true;
    } on PlatformException {
      // iOS 기본 메일 계정이 없어도 Gmail 등 다른 메일 앱이 mailto를 처리할 수 있다
      return launchUrl(mailtoUri(subject: subject, body: body));
    }
  }

  /// `Uri(queryParameters:)`는 공백을 `+`로 바꿔 메일 본문에 그대로 남으므로 직접 인코딩한다.
  static Uri mailtoUri({required String subject, required String body}) => Uri(
    scheme: 'mailto',
    path: AppConstants.supportEmail,
    query:
        'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
  );
}

/// 내려받은 이미지의 디스크 캐시
class ImageDiskCache {
  const ImageDiskCache();

  Future<int> sizeInBytes() async {
    final temporary = await getTemporaryDirectory();
    final directory = Directory('${temporary.path}/${DefaultCacheManager.key}');
    if (!directory.existsSync()) return 0;
    var total = 0;
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  Future<void> clear() async {
    await DefaultCacheManager().emptyCache();
    PaintingBinding.instance.imageCache.clear();
  }
}

/// 문의 메일에 함께 적는 앱·기기 정보
class DeviceDetails {
  const DeviceDetails({required this.appVersion, required this.device});

  final String appVersion;
  final String device;

  static Future<DeviceDetails> load() async {
    final package = await PackageInfo.fromPlatform();
    final plugin = DeviceInfoPlugin();
    final String device;
    if (Platform.isAndroid) {
      final info = await plugin.androidInfo;
      device =
          '${info.manufacturer} ${info.model} · Android ${info.version.release}';
    } else {
      final info = await plugin.iosInfo;
      device = '${info.model} · iOS ${info.systemVersion}';
    }
    return DeviceDetails(
      appVersion: '${package.version} (${package.buildNumber})',
      device: device,
    );
  }
}
