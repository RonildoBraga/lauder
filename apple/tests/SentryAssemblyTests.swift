#if DEBUG
  import RealityKit
  import Testing
  import UIKit
  import simd

  @testable import Lauder

  @MainActor
  struct SentryAssemblyTests {
    private struct Mismatch: Error { let reason: String }

    @Test func everySentryPictureMatchesTheIndependentStageAssembly() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSceneSprites()
      let atlas = try SpriteAtlas.load(appearance: .sentry)
      try #require(atlas.frames.count == 736)
      for frame in atlas.frames {
        let fighter = DuelFighter(
          position: [-3, -1.5], yaw: frame.yawDegrees * .pi / 180, health: 100)
        stage.presentSentrySpriteFixture(fighter, frame: frame)
        try verify(stage: stage, fighter: fighter, frame: frame, assembly: atlas.assembly)
        #expect(stage.enemyPresentation.rightGripGap <= 0.002)
      }
    }

    @Test func actualProxyAndSwordMutationsFailTheAssemblyCheck() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSceneSprites()
      let atlas = try SpriteAtlas.load(appearance: .sentry)
      let frame = atlas.frame(clip: "thrust", direction: 3, sample: 6)
      let fighter = DuelFighter(position: [1.5, 0.3], yaw: 0, health: 100)
      stage.presentSentrySpriteFixture(fighter, frame: frame)
      try verify(stage: stage, fighter: fighter, frame: frame, assembly: atlas.assembly)

      let proxy = try #require(
        stage.root.findEntity(named: "enemy.proxy.\(MannequinLibrary.shared.proxies[0].name)")
          as? ModelEntity)
      let position = proxy.position
      proxy.position.x += 0.02
      #expect(throws: Mismatch.self) {
        try verify(stage: stage, fighter: fighter, frame: frame, assembly: atlas.assembly)
      }
      proxy.position = position
      try verify(stage: stage, fighter: fighter, frame: frame, assembly: atlas.assembly)

      let blade = try #require(stage.root.findEntity(named: "enemy.blade") as? ModelEntity)
      let scale = blade.scale
      blade.scale.x *= 1.2
      #expect(throws: Mismatch.self) {
        try verify(stage: stage, fighter: fighter, frame: frame, assembly: atlas.assembly)
      }
      blade.scale = scale
      try verify(stage: stage, fighter: fighter, frame: frame, assembly: atlas.assembly)
    }

    private func verify(
      stage: DuelStage, fighter: DuelFighter, frame: SpriteAtlas.Frame,
      assembly: SpriteAtlas.Assembly
    ) throws {
      let expectedNames = Set(
        MannequinLibrary.shared.proxies.map(\.name) + ["blade", "crossguard", "grip"])
      guard frame.boxes.count == 20, Set(frame.boxes.map(\.name)) == expectedNames else {
        throw Mismatch(reason: "sentry part membership \(frame.id)")
      }
      guard let shield = stage.root.findEntity(named: "enemy.shield"), !shield.isEnabled else {
        throw Mismatch(reason: "sentry shield must remain hidden")
      }
      let ground = SIMD3<Float>(
        fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y)
      let equipment: Set<String> = ["blade", "crossguard", "grip"]
      for box in frame.boxes {
        let name = equipment.contains(box.name) ? "enemy.\(box.name)" : "enemy.proxy.\(box.name)"
        guard let entity = stage.root.findEntity(named: name) as? ModelEntity,
          let model = entity.model, model.materials.count == 1,
          let material = model.materials.first as? SimpleMaterial
        else { throw Mismatch(reason: "missing actual reference part \(name)") }
        let position = ground + SIMD3<Float>(box.position[0], box.position[1], box.position[2])
        let rotation = SIMD4<Float>(
          box.rotation[0], box.rotation[1], box.rotation[2], box.rotation[3])
        guard simd_distance(entity.position(relativeTo: stage.root), position) < 0.0003,
          abs(simd_dot(entity.orientation(relativeTo: stage.root).vector, rotation)) > 0.99999,
          simd_distance(entity.scale, SIMD3<Float>(repeating: 1)) < 0.00001,
          simd_distance(
            model.mesh.bounds.extents, SIMD3<Float>(box.size[0], box.size[1], box.size[2]))
            < 0.00001
        else { throw Mismatch(reason: "transform/size \(frame.id) / \(name)") }
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard material.color.tint.getRed(&red, green: &green, blue: &blue, alpha: &alpha),
          simd_distance(
            SIMD3<Float>(Float(red), Float(green), Float(blue)),
            SIMD3<Float>(box.colour[0], box.colour[1], box.colour[2])) < 0.00001,
          alpha == 1, material.color.texture == nil,
          material.roughness == .float(assembly.roughness),
          material.metallic == .float(assembly.metallic)
        else { throw Mismatch(reason: "material \(frame.id) / \(name)") }
      }
    }
  }
#endif
