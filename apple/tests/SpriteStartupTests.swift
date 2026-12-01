import Foundation
import RealityKit
import Testing

@testable import Lauder

@Suite(.serialized)
@MainActor
struct SpriteStartupTests {
  enum LoadFailure: Error { case missingPage }

  @Test func loadingAndFailedSpritesCannotAdvanceInvisibleGameplay() async {
    let world = GameWorld()
    world.controls.setActive(true)
    defer { world.stop() }
    var release: (() -> Void)?
    let startup = Task {
      await world.prepareSpritePilot {
        await withCheckedContinuation { continuation in
          release = { continuation.resume() }
        }
        throw LoadFailure.missingPage
      }
    }
    while release == nil { await Task.yield() }
    let position = world.run.hero.position
    let elapsed = world.simulation.elapsed
    let raw = InputRules.Raw(controllerAttack: true, controllerDodge: true, right: true)
    world.update(raw: raw, deltaTime: 1)
    #expect(world.run.hero.position == position)
    #expect(world.simulation.elapsed == elapsed)
    #expect(world.run.hero.action == nil)
    release?()
    await startup.value
    #expect(world.spriteFailure != nil)
    #expect(!world.spriteEnabled)
    #expect(!world.houseTexturesEnabled)
    world.setActive(true)
    world.setActive(false)
    world.setActive(true)
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: raw, deltaTime: 1)
    world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
    #expect(world.run.hero.position == position)
    #expect(world.simulation.elapsed == elapsed)
    #expect(world.run.hero.action == nil)
    #expect(!world.isActive)
    #expect(!world.isPaused)
  }
  #if DEBUG
    @Test func ordinarySceneAndLegacyWorkshopLoadTheirOwnActualRenderers() async throws {
      let name = "lauder-sprite-startup-" + UUID().uuidString
      let config = try #require(UserDefaults(suiteName: name))
      defer { config.removePersistentDomain(forName: name) }
      config.set(true, forKey: "LauderSpritePilot")
      let scene = GameWorld()
      await scene.prepareSpritePilot(defaults: config)
      #expect(scene.spriteFailure == nil && scene.spriteEnabled && scene.sceneSpritesEnabled)
      #expect(!scene.houseTexturesEnabled && scene.sceneSpritePieceCount == 131)
      scene.stop()
      config.set(true, forKey: "LauderHouseTextures")
      let legacy = GameWorld()
      await legacy.prepareSpritePilot(defaults: config)
      #expect(legacy.spriteFailure == nil && legacy.spriteEnabled && legacy.houseTexturesEnabled)
      #expect(!legacy.sceneSpritesEnabled && legacy.sceneSpritePieceCount == 0)
      legacy.stop()
    }
  #endif

  #if !DEBUG && LAUDER_HOUSE_LIGHTING_PREVIEW
    @Test func releaseHousePreviewIgnoresDiagnosticAndSpriteOverrides() async throws {
      let name = "lauder-release-house-startup-" + UUID().uuidString
      let config = try #require(UserDefaults(suiteName: name))
      defer { config.removePersistentDomain(forName: name) }
      config.set(false, forKey: "LauderHouseLighting")
      config.set(true, forKey: "LauderSpritePilot")
      config.set(true, forKey: "LauderSceneSprites")
      config.set(true, forKey: "LauderHouseTextures")
      config.set("workshop", forKey: "LauderHouseView")
      config.set("indoor-3d", forKey: "LauderRoomLightingView")
      config.set(true, forKey: "LauderHouseSunOff")
      config.set(true, forKey: "LauderHouseCandlesOff")
      config.set(true, forKey: "LauderHouseBlockersOff")
      let world = GameWorld()
      defer { world.stop() }
      let start = world.run.hero.position
      await world.prepareSpritePilot(defaults: config)
      #expect(world.spriteFailure == nil)
      #expect(world.houseLightingEnabled)
      #expect(!world.spriteEnabled && !world.sceneSpritesEnabled && !world.houseTexturesEnabled)
      #expect(world.root.findEntity(named: "house-lighting") != nil)
      #expect(world.root.findEntity(named: "house-lighting.shadow-blockers") != nil)
      #expect(world.houseLightingValidationErrors.isEmpty)
      #expect(
        world.root.findEntity(named: "duel.camera")?.components[ToneMappingComponent.self]?.exposure
          == 2)
      let lighting = world.houseLightingSnapshot
      #expect(lighting["sunEnabled"] as? Bool == true)
      #expect(lighting["candlesEnabled"] as? Bool == true)
      #expect(lighting["imageBasedLight"] as? String == "none")
      let actors = try #require(lighting["actors"] as? [[String: Any]])
      #expect(
        actors.contains { $0["id"] as? String == "hero" && $0["zones"] as? [String] == ["outside"] }
      )
      #expect(actors.allSatisfy { $0["layersValid"] as? Bool == true })
      let candles = try #require(lighting["candles"] as? [[String: Any]])
      #expect(candles.count == 6)
      for floor in ["cellar", "ground", "upper"] {
        #expect(candles.filter { $0["zone"] as? String == floor }.count == 2)
      }
      #expect(candles.allSatisfy { $0["enabled"] as? Bool == false })
      #expect(world.run.hero.position == start)
      #expect(!world.isPaused)
      #expect(world.projection(aspect: 1).orthographicHeight != nil)
    }
  #endif

}
