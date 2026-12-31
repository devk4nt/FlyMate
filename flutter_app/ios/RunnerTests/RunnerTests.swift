import AVFoundation
import Testing
import UIKit

@testable import Runner

@MainActor
struct RunnerTests {
  @Test
  func 외부_재생을_켜도_꺼진_상태를_유지한다() {
    let player = AVPlayer()
    player.allowsExternalPlayback = true
    #expect(!player.allowsExternalPlayback)
  }

  @Test
  func 스크린샷_보호를_켜고_꺼도_창의_위치와_크기가_그대로다() async throws {
    var window = ScreenshotShield.flutterWindow
    for _ in 0..<50 where window?.layer.superlayer == nil {
      try await Task.sleep(nanoseconds: 100_000_000)
      window = ScreenshotShield.flutterWindow
    }
    let layer = try #require(window?.layer)
    let root = try #require(layer.superlayer)
    let frame = layer.convert(layer.bounds, to: root)

    let shield = ScreenshotShield()
    for isEnabled in [true, false, true, false] {
      shield.setEnabled(isEnabled)
      try await Task.sleep(nanoseconds: 300_000_000)
      #expect(layer.superlayer !== root)
      #expect(layer.convert(layer.bounds, to: root) == frame)
    }
  }
}
