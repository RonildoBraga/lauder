#if DEBUG
  import Foundation
  import RealityKit
  import Testing
  import UIKit
  import simd

  @testable import Lauder

  @MainActor
  struct SpriteAssemblyTests {
    private struct Mismatch: Error { let reason: String }

    @Test func everyCapturedProxyAndEquipmentPartMatchesTheActualStage() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let atlas = stage.spritePilot!.resources.atlas
      for frame in atlas.frames {
        let fighter = DuelFighter(
          position: [-3, -1.5],
          yaw: frame.yawDegrees * .pi / 180, health: 100)
        stage.presentSpriteFixture(fighter, frame: frame)
        try verify(stage: stage, frame: frame, assembly: atlas.assembly)
      }
    }

    @Test func semanticGuardRejectsRealProxyTransformSizeColourAndDeclaredAssemblyDrift()
      async throws
    {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let atlas = stage.spritePilot!.resources.atlas
      let frame = atlas.frame(clip: "idle", direction: 3, sample: 0)
      stage.presentSpriteFixture(DuelFighter(position: .zero, yaw: 0, health: 100), frame: frame)
      try verify(stage: stage, frame: frame, assembly: atlas.assembly)
      let proxy = try #require(
        stage.root.findEntity(
          named:
            "hero.proxy.\(MannequinLibrary.shared.proxies[0].name)") as? ModelEntity)
      let original = proxy.transform
      let hand = stage.spriteReferenceLandmarks()["handR"]
      proxy.position.x += 0.02
      proxy.orientation *= simd_quatf(angle: 0.1, axis: [0, 1, 0])
      #expect(stage.spriteReferenceLandmarks()["handR"] == hand)
      #expect(throws: Mismatch.self) {
        try verify(stage: stage, frame: frame, assembly: atlas.assembly)
      }
      proxy.transform = original
      let blade = try #require(stage.root.findEntity(named: "hero.blade") as? ModelEntity)
      blade.scale.x = 1.2
      #expect(throws: Mismatch.self) {
        try verify(stage: stage, frame: frame, assembly: atlas.assembly)
      }
      blade.scale = SIMD3<Float>(repeating: 1)
      let materials = proxy.model!.materials
      var changed = try #require(materials.first as? SimpleMaterial)
      changed.color.tint = .red
      proxy.model?.materials = [changed]
      #expect(throws: Mismatch.self) {
        try verify(stage: stage, frame: frame, assembly: atlas.assembly)
      }
      proxy.model?.materials = materials
      let url = try #require(Bundle.main.url(forResource: "mannequin-atlas", withExtension: "json"))
      var data = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
      var assembly = data["assembly"] as! [String: Any]
      var equipment = assembly["equipment"] as! [String: Any]
      equipment["bladeSize"] = [0.18, 0.075, 1.45]
      assembly["equipment"] = equipment
      data["assembly"] = assembly
      let altered = try JSONDecoder().decode(
        SpriteAtlas.self,
        from: JSONSerialization.data(withJSONObject: data))
      #expect(throws: Mismatch.self) {
        try verify(stage: stage, frame: frame, assembly: altered.assembly)
      }
    }

    private func verify(
      stage: DuelStage, frame: SpriteAtlas.Frame,
      assembly: SpriteAtlas.Assembly
    ) throws {
      let library = MannequinLibrary.shared
      let reference = stage.spriteReferenceLandmarks()
      guard let ground = reference["ground"] else { throw Mismatch(reason: "missing actual root") }
      let e = assembly.equipment
      var action: DuelAction?
      if frame.clip == "slash" || frame.clip == "dodge" {
        var value = DuelAction(
          kind: frame.clip == "slash" ? .slash : .dodge, direction: [0, -1])
        let p = value.profile
        let progress = frame.phaseProgress!
        switch frame.phase! {
        case "windup": value.elapsed = progress * p.windup
        case "active": value.elapsed = p.windup + progress * p.active
        default: value.elapsed = p.windup + p.active + progress * p.recovery
        }
        action = value
      }
      let turn = simd_quatf(angle: action?.bladeAngle ?? 0, axis: [0, 1, 0])
      let hilt = SIMD3<Float>(0, e.weaponHeight, 0) + turn.act([0, 0, -e.hiltDistance])
      let rightGrip = hilt + turn.act([0, 0, e.gripOffset])
      var world = library.world(library.sample(frame.clip, time: frame.poseTime))
      if frame.clip == "guard" { library.brace(&world) }
      library.ground(&world)
      _ = library.fitArm(side: "R", target: rightGrip, world: &world)
      let fixedShield = SIMD3<Float>(e.shieldHoldPosition)
      if frame.clip == "guard" {
        _ = library.fitArm(side: "L", target: fixedShield + [0, 0, e.gripOffset], world: &world)
      }
      let yaw = simd_quatf(angle: frame.yawDegrees * .pi / 180, axis: [0, 1, 0])

      func part(_ name: String, local: MannequinJointPose, size: [Float], colour: String) throws {
        guard let entity = stage.root.findEntity(named: name) as? ModelEntity,
          let model = entity.model, let material = model.materials.first as? SimpleMaterial,
          let tint = assembly.palette[colour]
        else { throw Mismatch(reason: "missing part \(name)") }
        let position = ground + yaw.act(local.position)
        let rotation = yaw * local.rotation
        let actualRotation = entity.orientation(relativeTo: stage.root)
        guard simd_distance(entity.position(relativeTo: stage.root), position) < 0.0003,
          abs(simd_dot(actualRotation.vector, rotation.vector)) > 0.99999,
          simd_distance(entity.scale, SIMD3<Float>(repeating: 1)) < 0.00001,
          simd_distance(model.mesh.bounds.extents, SIMD3(size[0], size[1], size[2])) < 0.00001
        else {
          throw Mismatch(reason: "transform/size \(frame.id) / \(name)")
        }
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard material.color.tint.getRed(&red, green: &green, blue: &blue, alpha: &alpha),
          simd_distance(
            SIMD3<Float>(Float(red), Float(green), Float(blue)),
            SIMD3(tint[0], tint[1], tint[2])) < 0.00001,
          alpha == 1, material.color.texture == nil,
          material.roughness == .float(assembly.roughness),
          material.metallic == .float(assembly.metallic)
        else {
          throw Mismatch(reason: "material \(frame.id) / \(name)")
        }
      }
      for proxy in library.proxies {
        try part(
          "hero.proxy.\(proxy.name)",
          local: world[proxy.bone].applying(MannequinJointPose(proxy.position + proxy.rotation)),
          size: proxy.size, colour: proxy.accent ? "accent" : "limb")
        guard let entity = stage.root.findEntity(named: "hero.proxy.\(proxy.name)") else {
          throw Mismatch(reason: "missing proxy")
        }
        let expected = MannequinJointPose(proxy.position + proxy.rotation)
        guard simd_distance(entity.position, expected.position) < 0.00001,
          abs(simd_dot(entity.orientation.vector, expected.rotation.vector)) > 0.99999
        else {
          throw Mismatch(reason: "local proxy transform \(proxy.name)")
        }
      }
      let weapon = MannequinJointPose(position: hilt, rotation: turn)
      let identity = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
      try part(
        "hero.blade",
        local: weapon.applying(
          .init(
            position: [0, 0, -e.bladeSize[2] / 2],
            rotation: identity)), size: e.bladeSize, colour: "blade")
      try part("hero.crossguard", local: weapon, size: e.crossguardSize, colour: "grip")
      try part(
        "hero.grip", local: weapon.applying(.init(position: [0, 0, 0.09], rotation: identity)),
        size: e.gripSize, colour: "grip")
      let socket = library.sockets["L"]!
      let left = world[library.index("hand.L")].applying(
        .init(
          position: .zero,
          rotation: simd_quatf(vector: SIMD4(socket[0], socket[1], socket[2], socket[3]))))
      try part(
        "hero.shield",
        local: .init(
          position:
            frame.clip == "guard"
            ? fixedShield : left.position + left.rotation.act([0, 0, -e.gripOffset]),
          rotation: frame.clip == "guard" ? identity : left.rotation),
        size: e.shieldSize, colour: "shield")
    }
  }
#endif
