import Foundation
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

}
