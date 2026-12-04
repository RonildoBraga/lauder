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
        capture.frames.count <= snapshot.boxes.count, "Every capture must have a live owner")
      for required in [
        "environment.section.house.cap", "environment.workshop-mark",
        "environment.service-mark",
        "environment.section.house.opening.house-entrance", "environment.doorstep.house-entrance",
      ] {
        #expect(snapshot.boxes.contains { $0.id == required }, "Missing house owner: \(required)")
      }
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("dungeon.shortcut.closed.part") })
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("dungeon.doorway.") })
      #expect(snapshot.boxes.contains { $0.id.hasPrefix("environment.roof.part") })
      let world = WorldPresentationDefinition.shared.environment
      #expect(Set(world.floors.map(\.level)) == [DungeonLayout.Level.ground.rawValue])
      #expect(Set(world.walls.map(\.level)) == [DungeonLayout.Level.ground.rawValue])
      #expect(world.stairs.isEmpty && DungeonLayout.stairs.isEmpty)
      #expect(!snapshot.boxes.contains { $0.id.hasSuffix(".outside") })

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

    @Test func spriteOwnersRetainTheirBoundsAndRepeatedPreparationIsIdempotent() async throws {
      let stage = DuelStage()
      let snapshot = stage.houseSpriteSnapshot
      try await stage.enableHouseSprites()
      #expect(stage.houseSpritePieceCount == snapshot.boxes.count)
      #expect(stage.houseSpriteRGBABytes == (try atlas()).rgba8BaseBytes)
      #expect(stage.sectionValidationErrors.isEmpty)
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

    @Test func concurrentSpriteRequestsShareOnePreparedAppearance() async throws {
      let stage = DuelStage()
      async let first: Void = stage.enableHouseSprites()
      async let second: Void = stage.enableHouseSprites()
      _ = try await (first, second)
      #expect(stage.houseSpritePieceCount == stage.houseSpriteSnapshot.boxes.count)
      #expect(stage.sectionValidationErrors.isEmpty)
    }

    @Test(arguments: [false, true], [false, true])
    func staticMissionPropsFollowInteriorEligibilityWithoutChangingCaptureInventory(
      recovered: Bool, healed: Bool
    ) async throws {
      let stage = DuelStage()
      let inventory = stage.houseSpriteSnapshot.boxes
      try await stage.enableHouseSprites()
      let names = [
        "dungeon.supplies.available", "dungeon.supplies.recovered", "dungeon.healing.available",
        "dungeon.healing.spent", "environment.shortcut-control",
      ]
      let props = try names.map { try #require(stage.root.findEntity(named: $0)) }
      for (point, inside, full): (SIMD2<Float>, Bool, Bool) in [
        ([-3.25, -8.2], false, false), ([-8, -2], true, false),
        ([-15.25, -8.2], false, false), ([-3.25, -8.2], false, true),
        ([-8, -2], true, false),
      ] {
        let fighter = DuelFighter(position: point, yaw: 0, health: 100)
        let view = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: point,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 2)
        stage.presentSpriteFixtureContext(
          fighter, projection: view, forceFullExterior: full,
          suppliesRecovered: recovered, healingUsed: healed)
        #expect(stage.interiorVisible == inside)
        #expect(props[0].isEnabledInHierarchy == (inside && !recovered))
        #expect(props[1].isEnabledInHierarchy == (inside && recovered))
        #expect(props[2].isEnabledInHierarchy == (inside && !healed))
        #expect(props[3].isEnabledInHierarchy == (inside && healed))
        #expect(props[4].isEnabledInHierarchy == inside)
        if !inside {
          #expect((stage.cutawayLevels["house"] != nil) == !full)
        }
        let door = try #require(stage.root.findEntity(named: "dungeon.shortcut.closed"))
        let exit = try #require(stage.root.findEntity(named: "dungeon.exit"))
        #expect(door.isEnabled && exit.isEnabledInHierarchy)
        #expect(stage.houseSpriteSnapshot.boxes == inventory)
        #expect(stage.houseSpritePieceCount == inventory.count)
      }
    }
  }
#endif
