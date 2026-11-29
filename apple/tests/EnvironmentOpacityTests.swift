import Testing

@testable import Lauder

@MainActor
struct EnvironmentOpacityTests {
  @Test func anOverheadSupportingFloorBecomesTranslucentImmediately() {
    var appearance = EnvironmentPresentation.Appearance()
    appearance.update(
      hidden: false, deltaTime: 1 / 120, immediate: false, delayRestore: false,
      visibleOpacity: 0.22)
    #expect(appearance.opacity == 0.22)
  }

  @Test func aHiddenSupportingFloorCanFadeToTranslucentThenBecomeOpaque() {
    var appearance = EnvironmentPresentation.Appearance(opacity: 0)
    for _ in 0..<30 {
      appearance.update(
        hidden: false, deltaTime: 1 / 60, immediate: false, delayRestore: false,
        visibleOpacity: 0.22)
      #expect(appearance.opacity > 0 && appearance.opacity <= 0.22)
    }
    #expect(appearance.opacity == 0.22)
    for _ in 0..<30 {
      appearance.update(hidden: false, deltaTime: 1 / 60, immediate: false, delayRestore: false)
      #expect(appearance.opacity >= 0.22 && appearance.opacity <= 1)
    }
    #expect(appearance.opacity == 1)
  }

  @Test func firstPresentationAndSubsequentHidingRespectTheVisibleOpacityTarget() {
    var appearance = EnvironmentPresentation.Appearance()
    appearance.update(
      hidden: false, deltaTime: 0, immediate: true, delayRestore: false, visibleOpacity: 0.22)
    #expect(appearance.opacity == 0.22)
    appearance.update(
      hidden: true, deltaTime: 0, immediate: true, delayRestore: false, visibleOpacity: 0.22)
    #expect(appearance.opacity == 0)
    appearance.update(
      hidden: false, deltaTime: 0, immediate: true, delayRestore: false, visibleOpacity: 0.22)
    #expect(appearance.opacity == 0.22)
  }
}
