import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var screenProtection: ScreenProtection?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 앱이 켜져 있을 때의 알림 표시와 로컬 알림 탭 처리
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    screenProtection = ScreenProtection(messenger: messenger)
    LegacySession.register(messenger: messenger)
  }
}

/// iOS는 캡처를 막을 수 없어, 화면 녹화·미러링이 시작되면 Dart에 알려 영상을 가린다.
private final class ScreenProtection {
  private let channel: FlutterMethodChannel
  private var isSecure = false
  private var observer: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.flymate.app/screen_protection",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setSecure" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.isSecure = call.arguments as? Bool ?? false
      self?.notify()
      result(nil)
    }
    observer = NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.notify()
    }
  }

  private func notify() {
    channel.invokeMethod("captureChanged", arguments: isSecure && UIScreen.main.isCaptured)
  }
}

/// 네이티브 앱(1.x)이 키체인에 남긴 Supabase 세션을 읽어, 업데이트 후에도 로그인을 유지한다.
private enum LegacySession {
  private struct Session: Decodable {
    let refreshToken: String

    private enum CodingKeys: String, CodingKey {
      case refreshToken
      case refreshTokenSnakeCase = "refresh_token"
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      refreshToken = try container.decodeIfPresent(String.self, forKey: .refreshToken)
        ?? container.decode(String.self, forKey: .refreshTokenSnakeCase)
    }
  }

  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(
      name: "com.flymate.app/legacy_session",
      binaryMessenger: messenger
    ).setMethodCallHandler { call, result in
      guard let key = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "refreshToken":
        result(refreshToken(key: key))
      case "clear":
        SecItemDelete(query(key: key) as CFDictionary)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func refreshToken(key: String) -> String? {
    var query = query(key: key)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
          let data = item as? Data
    else { return nil }
    return try? JSONDecoder().decode(Session.self, from: data).refreshToken
  }

  /// supabase-swift의 KeychainLocalStorage와 같은 항목을 가리킨다.
  private static func query(key: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "supabase.gotrue.swift",
      kSecAttrAccount as String: key,
    ]
  }
}
