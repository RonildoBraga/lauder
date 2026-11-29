import Testing
import UIKit
import simd

@testable import Lauder

@MainActor
struct HUDReadabilityTests {
  @Test
  func prominentActionTextRetainsReadableContrastInEitherAppearance() throws {
    for appearance in [UIUserInterfaceStyle.light, .dark] {
      let traits = UITraitCollection(userInterfaceStyle: appearance)
      let foreground = try luminance(UIColor(HUDStyle.prominentText).resolvedColor(with: traits))
      let background = try luminance(UIColor(HUDStyle.ink).resolvedColor(with: traits))
      let contrast = (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05)
      #expect(contrast >= 4.5, "the primary outcome action must retain readable light text")
      #expect(foreground > background)
    }
  }

  @Test
  func introductoryGuidanceDismissesOnlyAfterReadyGameplayInput() {
    let world = GameWorld()
    #expect(!world.hasReceivedInput)
    world.update(raw: .init(up: true), deltaTime: 1 / 60)
    #expect(!world.hasReceivedInput, "held input at the release gate is ignored")
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: .init(stick: [0.1, 0]), deltaTime: 1 / 60)
    world.update(raw: .init(up: true, down: true), deltaTime: 1 / 60)
    #expect(!world.hasReceivedInput, "dead-zone input and opposing keys are not movement")
    let before = world.run.hero.position
    world.update(raw: .init(right: true), deltaTime: 1 / 60)
    #expect(world.hasReceivedInput)
    #expect(simd_distance(before, world.run.hero.position) > 0)
    world.retry()
    #expect(world.hasReceivedInput, "already learned controls remain dismissed after Retry")
  }

  @Test
  func pauseAndSuppressedCombatDoNotDismissGuidanceBeforeFreshPlay() {
    let world = GameWorld()
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
    #expect(world.isPaused && !world.hasReceivedInput)
    world.update(
      raw: .init(up: true, keyboardAttack: true, keyboardSprint: true), deltaTime: 1 / 60)
    #expect(!world.hasReceivedInput && world.run.hero.action == nil)
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
    #expect(!world.isPaused && !world.hasReceivedInput)
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: .init(keyboardAttack: true), deltaTime: 1 / 60)
    #expect(world.hasReceivedInput && world.run.hero.action?.kind == .slash)
  }

  private func luminance(_ color: UIColor) throws -> Double {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    try #require(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
    #expect(alpha == 1)
    func linear(_ value: CGFloat) -> Double {
      let channel = Double(value)
      return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }
}
