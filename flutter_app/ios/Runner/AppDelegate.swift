import AVFoundation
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
    ExternalPlayback.disable()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    screenProtection = ScreenProtection(messenger: messenger)
    LegacySession.register(messenger: messenger)
    LegacySmileReminders.register(messenger: messenger)
  }
}

/// 스크린샷에서 영상을 빼고, 화면 녹화·미러링이 시작되면 Dart에 알려 영상을 가린다.
private final class ScreenProtection {
  private let channel: FlutterMethodChannel
  private let shield = ScreenshotShield()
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
      let isSecure = call.arguments as? Bool ?? false
      self?.isSecure = isSecure
      self?.shield.setEnabled(isSecure)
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

/// 창을 보안 입력칸의 레이어 안에 넣어 스크린샷에 찍히지 않게 한다.
///
/// 스크린샷을 막는 공개 API가 없어 네이티브 앱(1.x)의 플레이어와 같은 방식을 쓴다.
/// Flutter는 영상까지 한 뷰에 그리므로 플레이어가 아닌 창 전체를 넣는다.
/// iOS가 입력칸의 내부 구조를 바꾸면 화면은 그대로 두고 보호만 빠진다.
final class ScreenshotShield {
  private let field = UITextField()
  private weak var window: UIWindow?

  func setEnabled(_ isEnabled: Bool) {
    if isEnabled, window == nil { attach() }
    field.isSecureTextEntry = isEnabled
  }

  private func attach() {
    // Mac에서 실행한 iOS 앱은 창 레이어를 옮기면 화면이 비어 버린다
    guard !ProcessInfo.processInfo.isiOSAppOnMac,
          let window = Self.flutterWindow,
          let root = window.layer.superlayer
    else { return }

    // 입력칸이 내부 레이어를 만들도록 잠깐만 붙인다.
    // 붙여 두면 뷰와 레이어의 포함 관계가 서로 물려 iOS 26에서 앱이 종료된다.
    field.semanticContentAttribute = .forceLeftToRight
    window.addSubview(field)
    field.layoutIfNeeded()
    field.removeFromSuperview()
    guard let canvas = field.subviews.first?.layer else { return }

    field.layer.frame = .zero
    root.addSublayer(field.layer)
    canvas.addSublayer(window.layer)
    self.window = window
  }

  static var flutterWindow: UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.rootViewController is FlutterViewController }
  }
}

/// 영상이 AirPlay로 다른 화면에 재생되지 않게 한다.
///
/// video_player는 외부 재생을 켜며 끄는 설정을 제공하지 않는다.
/// 이 앱에는 외부 재생을 허용할 영상이 없으므로 AVPlayer가 항상 끈 값을 받게 한다.
enum ExternalPlayback {
  private static let isDisabled: Bool = {
    let selector = #selector(setter: AVPlayer.allowsExternalPlayback)
    guard let method = class_getInstanceMethod(AVPlayer.self, selector) else { return false }
    typealias Setter = @convention(c) (AVPlayer, Selector, Bool) -> Void
    let original = unsafeBitCast(method_getImplementation(method), to: Setter.self)
    let disabled: @convention(block) (AVPlayer, Bool) -> Void = { player, _ in
      original(player, selector, false)
    }
    method_setImplementation(method, imp_implementationWithBlock(disabled))
    return true
  }()

  /// 여러 번 불러도 한 번만 적용된다.
  static func disable() {
    _ = isDisabled
  }
}

/// 네이티브 앱(1.x)이 예약해 둔 '1일 1미소' 알림을 지운다.
///
/// 플러그인은 숫자 ID만 취소할 수 있어, 두면 업데이트 뒤 최대 7일간 알림이 두 번 온다.
enum LegacySmileReminders {
  static let identifiers = (0..<7).map { "smile-reminder-\($0)" }

  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(
      name: "com.flymate.app/legacy_smile_reminders",
      binaryMessenger: messenger
    ).setMethodCallHandler { call, result in
      guard call.method == "cancel" else {
        result(FlutterMethodNotImplemented)
        return
      }
      UNUserNotificationCenter.current()
        .removePendingNotificationRequests(withIdentifiers: identifiers)
      result(nil)
    }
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
