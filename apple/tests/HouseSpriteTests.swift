#if DEBUG
  import Foundation
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct HouseSpriteTests {
    private func atlas() throws -> EnvironmentSprites.Atlas {
      let url = try #require(Bundle.main.url(forResource: "house-sprites", withExtension: "json"))
      return try JSONDecoder().decode(EnvironmentSprites.Atlas.self, from: Data(contentsOf: url))
    }

    @Test func everyActualHousePieceHasOneCaptureAndNoOutdoorGroundIsClaimed() throws {
      let stage = DuelStage()
      let snapshot = stage.houseSpriteSnapshot
      let capture = try atlas()
      #expect(snapshot.boxes.first { $0.id == "environment.section.house.cap" }?.unlit == true)
      try capture.validate(snapshot: snapshot)
      #expect(snapshot.boxes.allSatisfy { !$0.id.isEmpty })
      #expect(Set(snapshot.boxes.map(\.id)).count == snapshot.boxes.count)
      #expect(
        capture.frames.count < snapshot.boxes.count, "Repeated primitives must share pictures")
      for required in [
        "environment.section.house.cap", "environment.workshop-mark",
        "environment.service-mark", "environment.stairs.0", "environment.stairs.1",
        "environment.section.house.opening.house-entrance", "environment.doorstep.house-entrance",
      ] {
        #expect(snapshot.boxes.contains { $0.id == required }, "Missing house owner: \(required)")
      }
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("dungeon.shortcut.closed.part") })
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("dungeon.doorway.") })
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("environment.roof.part") })
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("environment.floor.upper.surface") })
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("environment.floor.cellar.surface") })
      #expect(!snapshot.boxes.contains { $0.id.hasSuffix(".outside") })
      let upper = try #require(stage.root.findEntity(named: "environment.floor.upper"))
      #expect(
        upper.children.contains { $0 is ModelEntity && $0.name.isEmpty },
        "Capture identities must not rename the original floor models")
    }

    @Test func missingOrChangedActualGeometryFailsBeforeAnyOwnerIsReplaced() throws {
      let stage = DuelStage()
      let capture = try atlas()
      let original = stage.houseSpriteSnapshot
      let missing = EnvironmentSprites.Snapshot(version: 1, boxes: Array(original.boxes.dropLast()))
      #expect(throws: SpriteAtlas.Failure.self) { try capture.validate(snapshot: missing) }
      let first = try #require(original.boxes.first)
      let moved = EnvironmentSprites.Box(
        id: first.id, size: first.size,
        position: [first.position[0] + 0.1, first.position[1], first.position[2]],
        rotation: first.rotation, colour: first.colour, unlit: first.unlit)
      let changed = EnvironmentSprites.Snapshot(
        version: 1, boxes: [moved] + original.boxes.dropFirst())
      #expect(throws: SpriteAtlas.Failure.self) { try capture.validate(snapshot: changed) }
      #expect(stage.houseSpritePieceCount == 0)
      #expect(stage.sectionValidationErrors.isEmpty)
    }

    @Test func spriteOwnersRetainTheirBoundsAndCannotLoadTheOldWorkshopConcurrently() async throws {
      let stage = DuelStage()
      let snapshot = stage.houseSpriteSnapshot
      try await stage.enableHouseSprites()
      #expect(stage.houseSpritePieceCount == snapshot.boxes.count)
      #expect(stage.houseSpriteRGBABytes == (try atlas()).rgba8BaseBytes)
      #expect(stage.sectionValidationErrors.isEmpty)
      await #expect(throws: SpriteAtlas.Failure.self) { try await stage.enableHouseTextures() }
      for box in snapshot.boxes {
        let image = try #require(stage.root.findEntity(named: box.id + ".sprite") as? ModelEntity)
        #expect(image.components[CollisionComponent.self] == nil)
        let material = try #require(image.model?.materials.first as? UnlitMaterial)
        #expect(material.readsDepth && material.writesDepth && material.opacityThreshold == 0.5)
        #expect(image.parent is ModelEntity)
        #expect((image.parent as? ModelEntity)?.model == nil)
      }
      let count = stage.houseSpritePieceCount
      try await stage.enableHouseSprites()
      #expect(
        stage.houseSpritePieceCount == count, "Repeated preparation must not duplicate geometry")
    }

    @Test func loweringAndEnteringTheHouseKeepsSpriteCapsAndSealedRoomsAuthoritative() async throws
    {
      let stage = DuelStage()
      try await stage.enableHouseSprites()
      func present(_ point: SIMD2<Float>) {
        let fighter = DuelFighter(position: point, yaw: 0, health: 100)
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView,
          over: point, orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 2)
        stage.presentSpriteFixtureContext(fighter, projection: projection)
      }
      present([-19.8, -5.5])
      #expect(stage.cutawayLevels["house"] == 0.28 && !stage.interiorVisible)
      let cap = try #require(stage.root.findEntity(named: "environment.section.house.cap"))
      let image = try #require(stage.root.findEntity(named: cap.name + ".sprite"))
      #expect(cap.isEnabledInHierarchy && image.isEnabledInHierarchy)
      #expect(abs(image.visualBounds(relativeTo: stage.root).max.y - 0.274) < 0.0001)
      let room = try #require(stage.root.findEntity(named: "environment.workshop-mark.sprite"))
      #expect(!room.isEnabledInHierarchy)
      present([-2, 1.2])
      #expect(stage.interiorVisible && !cap.isEnabledInHierarchy && room.isEnabledInHierarchy)
      #expect(stage.sectionValidationErrors.isEmpty)
      present([3.2, -3])
      #expect(!stage.interiorVisible && !room.isEnabledInHierarchy)
    }

    @Test func concurrentRendererRequestsCannotPrepareBothAppearances() async {
      let stage = DuelStage()
      let sprites = Task { @MainActor in
        do {
          try await stage.enableHouseSprites()
          return true
        } catch { return false }
      }
      let textures = Task { @MainActor in
        do {
          try await stage.enableHouseTextures()
          return true
        } catch { return false }
      }
      let results = await [sprites.value, textures.value]
      #expect(results.filter { $0 }.count == 1)
      #expect(stage.sectionValidationErrors.isEmpty)
    }
  }
#endif
