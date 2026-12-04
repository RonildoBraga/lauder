import Foundation
import RealityKit
import Testing

@testable import Lauder

@Suite(.serialized)
@MainActor
struct SpriteStartupTests {
  @Test func loadingAndFailedSpritesCannotAdvanceInvisibleGameplay() async {
    let world = GameWorld()
    world.controls.setActive(true)
    defer { world.stop() }
    var release: (() -> Void)?
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let startup = Task {
      await world.prepareScene {
        await withCheckedContinuation { continuation in
          release = { continuation.resume() }
        }
        _ = try Data(contentsOf: missing)
      }
    }
    while release == nil { await Task.yield() }
    let position = world.run.hero.position
    let elapsed = world.simulation.elapsed
    let raw = InputRules.Raw(controllerAttack: true, controllerDodge: true, right: true)
    world.update(raw: raw, deltaTime: 1)
    #expect(world.run.hero.position == position && world.simulation.elapsed == elapsed)
    #expect(world.run.hero.action == nil)
    release?()
    await startup.value
    #expect(world.spriteFailure != nil && !world.spriteEnabled)
    let stage = world.root.findEntity(named: "duel.stage")
    #expect(stage?.isEnabled == false)
    #expect(stage?.findEntity(named: "environment")?.isEnabledInHierarchy == false)
    #expect(stage?.findEntity(named: "duel.enemy")?.isEnabledInHierarchy == false)
    world.setActive(true)
    world.setActive(false)
    world.setActive(true)
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: raw, deltaTime: 1)
    world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
    #expect(world.run.hero.position == position && world.simulation.elapsed == elapsed)
    #expect(world.run.hero.action == nil && !world.isActive && !world.isPaused)
  }

  @Test func ordinaryStartupLoadsAllSpritesWithoutLiveHouseLighting() async throws {
    let world = GameWorld()
    defer { world.stop() }
    let start = world.run.hero.position
    await world.prepareScene()
    #expect(world.spriteFailure == nil && world.spriteEnabled && world.sceneSpritesEnabled)
    #expect(world.root.findEntity(named: "duel.stage")?.isEnabled == true)
    #expect(world.run.hero.position == start && !world.isPaused)
    #expect(world.projection(aspect: 1).orthographicHeight != nil)
    let card = try #require(world.root.findEntity(named: "hero.sprite-pilot.card") as? ModelEntity)
    #expect(card.isEnabledInHierarchy)
    #expect(card.model?.materials.first is UnlitMaterial)
    var pending = [world.root]
    while let node = pending.popLast() {
      pending.append(contentsOf: node.children)
      #expect(node.components[SpotLightComponent.self] == nil)
      #expect(node.components[PointLightComponent.self] == nil)
      #expect(node.components[DirectionalLightComponent.Shadow.self] == nil)
    }
  }

  #if !DEBUG
    @Test func releaseIgnoresRetiredPreviewAndStaticCaptureOptions() async throws {
      let name = "lauder-release-sprite-startup-" + UUID().uuidString
      let config = try #require(UserDefaults(suiteName: name))
      defer { config.removePersistentDomain(forName: name) }
      config.set(true, forKey: "LauderHouseLighting")
      config.set(true, forKey: "LauderHouseTextures")
      config.set("workshop", forKey: "LauderHouseView")
      let world = GameWorld()
      defer { world.stop() }
      await world.prepareScene(defaults: config)
      #expect(world.spriteFailure == nil && world.spriteEnabled && world.sceneSpritesEnabled)
      #expect(!world.isPaused)
      #expect(world.root.findEntity(named: "house-lighting") == nil)
    }

    @Test func releaseContainsRuntimeSpritesAndExcludesRetiredRendererAssets() throws {
      for (name, ext) in [
        ("house-level", "json"), ("mannequin", "json"), ("sprite-lighting", "json"),
        ("mannequin-atlas", "json"), ("sentry-atlas", "json"), ("house-sprites", "json"),
        ("sword-swing", "wav"), ("strike-body", "wav"), ("strike-block", "wav"),
        ("prepare-sweep", "wav"), ("prepare-thrust", "wav"),
      ] {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: ext))
        #expect(try Data(contentsOf: url).count > 0)
      }
      let enumerator = try #require(
        FileManager.default.enumerator(at: Bundle.main.bundleURL, includingPropertiesForKeys: nil))
      let retired = [
        "candle-pilot", "room-comparison", "house-pilot", "house-indirect", "house-lighting",
      ]
      for case let url as URL in enumerator {
        #expect(!retired.contains { url.lastPathComponent.lowercased().hasPrefix($0) })
      }
    }
  #endif
}
