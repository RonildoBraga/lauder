#if DEBUG
  import RealityKit
  import Testing
  import UIKit
  import simd

  @testable import Lauder

  @MainActor
  struct SpriteTintTests {
    @Test func tintSurvivesFrameChangesWithoutChangingSharedResourcesOrHitFlash() async throws {
      let resources = try await SpritePilot.shared()
      let first = SpritePilot(resources: resources)
      let second = SpritePilot(resources: resources)
      let owner = Entity()
      owner.addChild(first.root)
      owner.addChild(second.root)
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      func present(_ sprite: SpritePilot, time: Float) {
        sprite.present(
          fighter: fighter, clip: "walk", time: time, reference: [:], relativeTo: owner)
      }
      func tint(_ sprite: SpritePilot) throws -> SIMD3<Float> {
        let material = try #require(sprite.card.model?.materials.first as? UnlitMaterial)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        try #require(material.color.tint.getRed(&r, green: &g, blue: &b, alpha: &a))
        return [Float(r), Float(g), Float(b)]
      }
      present(first, time: 0)
      present(second, time: 0)
      first.setTint([0.3, 0.5, 0.7])
      present(first, time: 0.3)
      #expect(simd_distance(try tint(first), [0.3, 0.5, 0.7]) < 0.00001)
      let untouched = try tint(second)
      #expect(simd_distance(untouched, SIMD3(repeating: 1)) < 0.00001, "shared tint: \(untouched)")
      fighter.hitFlash = 0.1
      present(first, time: 0.35)
      let flash = try tint(first)
      #expect(simd_distance(flash, SIMD3(repeating: 1)) < 0.00001, "flash tint: \(flash)")
      fighter.hitFlash = 0
      present(first, time: 0.5)
      #expect(simd_distance(try tint(first), [0.3, 0.5, 0.7]) < 0.00001)
    }
  }
#endif
