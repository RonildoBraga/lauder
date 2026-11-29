#if DEBUG
  import Foundation
  import RealityKit
  import Testing
  import UIKit
  import simd

  @testable import Lauder

  @MainActor
  struct BakeAssemblyTests {
    private struct Mismatch: Error { let reason: String }

    private func reference() throws -> BakeReference {
      let url = try #require(Bundle.main.url(forResource: "mannequin-atlas", withExtension: "json"))
      return try JSONDecoder().decode(BakeReference.self, from: Data(contentsOf: url))
    }

    private func show(_ frame: BakeReference.Frame, on stage: DuelStage) throws {
      stage.resetMotion()
      var fighter = DuelFighter(
        position: [1.2, -1.3], yaw: frame.yawDegrees * .pi / 180, health: 100)
      if frame.clip == "slash" || frame.clip == "dodge" {
        fighter.action = try action(frame)
      } else if frame.clip == "guard" {
        fighter.guarding = true
      } else if frame.clip == "run" || frame.clip == "walk" {
        let clip = try #require(MannequinLibrary.shared.clips[frame.clip])
        // One complete cycle selects the looping sample zero without a zero-distance idle.
        let time = frame.poseTime == 0 ? clip.duration : frame.poseTime
        let distance = time * clip.nominalSpeed
        let forward = Movement.facing(yaw: fighter.yaw)
        var before = fighter
        before.position -= forward * distance
        stage.presentHeroSnapshot(before, deltaTime: 0)
        let speed = frame.clip == "walk" ? clip.nominalSpeed : DuelSimulation.movementSpeed
        stage.presentHeroSnapshot(fighter, deltaTime: distance / speed)
        return
      }
      stage.presentHeroSnapshot(fighter, deltaTime: 0)
    }

    private func action(_ frame: BakeReference.Frame) throws -> DuelAction {
      let kind: DuelAction.Kind
      switch frame.clip {
      case "slash": kind = .slash
      case "dodge": kind = .dodge
      default: throw Mismatch(reason: "unknown action")
      }
      var value = DuelAction(kind: kind, direction: [0, -1])
      let p = value.profile
      let progress = try #require(frame.phaseProgress)
      switch try #require(frame.phase) {
      case "windup": value.elapsed = progress * p.windup
      case "active": value.elapsed = p.windup + progress * p.active
      case "recovery": value.elapsed = p.windup + p.active + progress * p.recovery
      default: throw Mismatch(reason: "unknown phase")
      }
      return value
    }

    @Test func everyBakedSampleMatchesActualStageLandmarksProxiesAndEquipment() throws {
      let data = try reference()
      #expect(data.frames.count == 416)
      let stage = DuelStage(style: .continuous)
      for frame in data.frames {
        try show(frame, on: stage)
        try verify(stage, frame: frame, assembly: data.assembly)
      }
    }

    @Test func guardShieldAndCapturedDepthGeometryCannotDrift() throws {
      let data = try reference()
      let frame = try #require(data.frames.first { $0.clip == "guard" && $0.yawDegrees == 0 })
      let stage = DuelStage(style: .continuous)
      try show(frame, on: stage)
      try verify(stage, frame: frame, assembly: data.assembly)
      let shield = try #require(stage.root.findEntity(named: "hero.shield"))
      let original = shield.transform
      shield.position.x += 0.03
      #expect(throws: Mismatch.self) {
        try verify(stage, frame: frame, assembly: data.assembly)
      }
      shield.transform = original
      try verify(stage, frame: frame, assembly: data.assembly)

      let url = try #require(Bundle.main.url(forResource: "mannequin-atlas", withExtension: "json"))
      var json = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
      var frames = try #require(json["frames"] as? [[String: Any]])
      let index = try #require(frames.firstIndex { $0["id"] as? String == frame.id })
      var boxes = try #require(frames[index]["boxes"] as? [[String: Any]])
      let shieldIndex = try #require(boxes.firstIndex { $0["name"] as? String == "shield" })
      var position = try #require(boxes[shieldIndex]["position"] as? [Double])
      position[1] += 0.04
      boxes[shieldIndex]["position"] = position
      frames[index]["boxes"] = boxes
      json["frames"] = frames
      let altered = try JSONDecoder().decode(
        BakeReference.self, from: JSONSerialization.data(withJSONObject: json))
      #expect(throws: Mismatch.self) {
        try verify(stage, frame: altered.frames[index], assembly: altered.assembly)
      }
    }

    @Test func semanticGuardRejectsBoneProxySizeMaterialEquipmentAndMetadataDrift() throws {
      let data = try reference()
      let frame = try #require(data.frames.first { $0.clip == "idle" && $0.yawDegrees == 0 })
      let stage = DuelStage(style: .continuous)
      try show(frame, on: stage)
      try verify(stage, frame: frame, assembly: data.assembly)
      func rejects() {
        #expect(throws: Mismatch.self) {
          try verify(stage, frame: frame, assembly: data.assembly)
        }
      }
      let hand = try #require(stage.root.findEntity(named: "hero.bone.hand.R"))
      let handTransform = hand.transform
      hand.position.x += 0.02
      rejects()
      hand.transform = handTransform
      let proxy = try #require(
        stage.root.findEntity(named: "hero.proxy.\(MannequinLibrary.shared.proxies[0].name)")
          as? ModelEntity)
      let original = proxy.transform
      proxy.position.x += 0.02
      rejects()
      proxy.transform = original
      proxy.orientation *= simd_quatf(angle: 0.1, axis: [0, 1, 0])
      rejects()
      proxy.transform = original
      let blade = try #require(stage.root.findEntity(named: "hero.blade") as? ModelEntity)
      blade.scale.x = 1.2
      rejects()
      blade.scale = SIMD3<Float>(repeating: 1)
      let originalModel = try #require(blade.model)
      for name in [proxy.name, "hero.weapon", "hero.shield"] {
        let node = try #require(stage.root.findEntity(named: name))
        node.isEnabled = false
        rejects()
        node.isEnabled = true
      }
      let body = try #require(stage.root.findEntity(named: "duel.hero"))
      for node in [body, proxy] {
        node.components.set(OpacityComponent(opacity: 0))
        rejects()
        node.components.remove(OpacityComponent.self)
      }
      let extra = ModelEntity(mesh: originalModel.mesh, materials: originalModel.materials)
      extra.name = "unexpected.visible.part"
      body.addChild(extra)
      rejects()
      extra.name = proxy.name
      rejects()
      extra.removeFromParent()
      blade.model?.mesh = .generateBox(size: [0.18, 0.075, 1.45])
      rejects()
      blade.model = originalModel
      var shifted = MeshDescriptor(name: "shifted-box")
      shifted.positions = .init(
        (0..<8).map { corner in
          SIMD3<Float>(
            corner & 1 == 0 ? -0.045 : 0.045,
            corner & 2 == 0 ? -0.0375 : 0.0375,
            corner & 4 == 0 ? -0.725 : 0.725) + [0.02, 0, 0]
        })
      shifted.primitives = .triangles([
        0, 1, 2, 1, 3, 2, 4, 6, 5, 5, 6, 7,
        0, 4, 1, 1, 4, 5, 2, 3, 6, 3, 7, 6,
        0, 2, 4, 2, 6, 4, 1, 5, 3, 3, 5, 7,
      ])
      blade.model?.mesh = try MeshResource.generate(from: [shifted])
      rejects()
      blade.model = originalModel
      let materials = try #require(proxy.model?.materials)
      var changed = try #require(materials.first as? SimpleMaterial)
      changed.triangleFillMode = .lines
      proxy.model?.materials = [changed]
      rejects()
      changed = try #require(materials.first as? SimpleMaterial)
      changed.color.tint = .red
      proxy.model?.materials = [changed]
      rejects()
      proxy.model?.materials = materials
      let grip = try #require(stage.root.findEntity(named: "hero.grip"))
      grip.position.z += 0.02
      rejects()
      grip.position.z -= 0.02
      let url = try #require(Bundle.main.url(forResource: "mannequin-atlas", withExtension: "json"))
      var json = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
      var assembly = try #require(json["assembly"] as? [String: Any])
      var equipment = try #require(assembly["equipment"] as? [String: Any])
      equipment["bladeSize"] = [0.18, 0.075, 1.45]
      assembly["equipment"] = equipment
      json["assembly"] = assembly
      let altered = try JSONDecoder().decode(
        BakeReference.self, from: JSONSerialization.data(withJSONObject: json))
      #expect(throws: Mismatch.self) {
        try verify(stage, frame: frame, assembly: altered.assembly)
      }
    }

    private func verify(
      _ stage: DuelStage, frame: BakeReference.Frame, assembly: BakeReference.Assembly
    ) throws {
      func entity(_ name: String) throws -> Entity {
        guard let value = stage.root.findEntity(named: name) else {
          throw Mismatch(reason: "missing \(name)")
        }
        return value
      }
      func check(_ condition: Bool, _ reason: String) throws {
        if !condition { throw Mismatch(reason: "\(frame.id): \(reason)") }
      }
      let library = MannequinLibrary.shared
      let body = try entity("duel.hero")
      func visibleModels(_ node: Entity) -> [Entity] {
        guard node.isEnabledInHierarchy else { return [] }
        let own = node.components[ModelComponent.self] == nil ? [] : [node]
        return own + node.children.flatMap { visibleModels($0) }
      }
      let actualModels = visibleModels(body)
      let expectedNames = Set(
        library.proxies.map { "hero.proxy.\($0.name)" }
          + ["hero.blade", "hero.crossguard", "hero.grip", "hero.shield"])
      try check(
        actualModels.count == 21 && actualModels.count == expectedNames.count
          && Set(actualModels.map(\.name)) == expectedNames,
        "visible model coverage")
      let ground = body.position(relativeTo: stage.root)
      let e = assembly.equipment
      let weapon = try entity("hero.weapon")
      let markers: [String: SIMD3<Float>] = [
        "ground": ground,
        "root": try entity("hero.bone.\(library.bones[0].name)").position(relativeTo: stage.root),
        "footL": try entity("hero.bone.foot.L").position(relativeTo: stage.root),
        "footR": try entity("hero.bone.foot.R").position(relativeTo: stage.root),
        "handL": try entity("hero.bone.hand.L").position(relativeTo: stage.root),
        "handR": try entity("hero.bone.hand.R").position(relativeTo: stage.root),
        "rightGrip": weapon.convert(position: [0, 0, e.gripOffset], to: stage.root),
        "hilt": weapon.position(relativeTo: stage.root),
        "bladeTip": weapon.convert(position: [0, 0, -e.bladeSize[2]], to: stage.root),
        "shieldGrip": try entity("hero.shield").convert(
          position: [0, 0, e.gripOffset], to: stage.root),
      ]
      try check(Set(markers.keys) == Set(frame.landmarks.keys), "landmark coverage")
      for (name, point) in markers {
        let expected = try #require(frame.landmarks[name])
        try check(simd_distance(point - ground, SIMD3(expected)) < 0.0003, "landmark \(name)")
      }
      try check(stage.heroPresentation.selectedClip == frame.clip, "selected clip")
      let clip = try #require(library.clips[frame.clip])
      let sampled = stage.heroPresentation.sampledPoseTime
      let phaseTime = clip.loop ? sampled.truncatingRemainder(dividingBy: clip.duration) : sampled
      let timeError = abs(phaseTime - frame.poseTime)
      try check(
        min(timeError, clip.loop ? abs(timeError - clip.duration) : timeError) < 0.00001,
        "pose time")
      let angle: Float
      if frame.clip == "slash" || frame.clip == "dodge" {
        angle = try action(frame).bladeAngle
      } else {
        angle = 0
      }
      let turn = simd_quatf(angle: angle, axis: [0, 1, 0])
      let hilt = SIMD3<Float>(0, e.weaponHeight, 0) + turn.act([0, 0, -e.hiltDistance])
      let target = hilt + turn.act([0, 0, e.gripOffset])
      var world = library.world(library.sample(frame.clip, time: frame.poseTime))
      if frame.clip == "guard" { library.brace(&world) }
      library.ground(&world)
      _ = library.fitArm(side: "R", target: target, world: &world)
      let fixedShield = SIMD3<Float>(e.shieldHoldPosition)
      if frame.clip == "guard" {
        _ = library.fitArm(side: "L", target: fixedShield + [0, 0, e.gripOffset], world: &world)
      }
      let yaw = simd_quatf(angle: frame.yawDegrees * .pi / 180, axis: [0, 1, 0])
      let localBones = library.local(world)
      for (index, bone) in library.bones.enumerated() {
        let node = try entity("hero.bone.\(bone.name)")
        try check(
          simd_distance(
            node.position(relativeTo: stage.root), ground + yaw.act(world[index].position))
            < 0.0003
            && abs(
              simd_dot(
                node.orientation(relativeTo: stage.root).vector,
                (yaw * world[index].rotation).vector)) > 0.99999
            && simd_distance(node.position, localBones[index].position) < 0.00001
            && abs(simd_dot(node.orientation.vector, localBones[index].rotation.vector)) > 0.99999,
          "bone transform \(bone.name)")
      }
      for side in ["L", "R"] {
        let socket = try #require(library.sockets[side])
        let rotation = simd_quatf(vector: SIMD4(socket))
        let expected = world[library.index("hand.\(side)")].applying(
          .init(position: .zero, rotation: rotation))
        let node = try entity("hero.socket.hand.\(side)")
        try check(
          simd_distance(node.position, .zero) < 0.00001
            && abs(simd_dot(node.orientation.vector, rotation.vector)) > 0.99999
            && simd_distance(
              node.position(relativeTo: stage.root), ground + yaw.act(expected.position))
              < 0.0003
            && abs(
              simd_dot(
                node.orientation(relativeTo: stage.root).vector,
                (yaw * expected.rotation).vector)) > 0.99999,
          "socket transform \(side)")
      }

      func part(_ name: String, local: MannequinJointPose, size: [Float], colour: String) throws {
        guard let node = try entity(name) as? ModelEntity, let model = node.model,
          let material = model.materials.first as? SimpleMaterial,
          let tint = assembly.palette[colour]
        else { throw Mismatch(reason: "missing model/material \(name)") }
        var ancestor: Entity? = node
        var opacity: Float = 1
        while let current = ancestor {
          opacity *= current.components[OpacityComponent.self]?.opacity ?? 1
          ancestor = current.parent
        }
        try check(opacity.isFinite && abs(opacity - 1) < 0.00001, "ancestor opacity \(name)")
        try check(
          simd_distance(node.position(relativeTo: stage.root), ground + yaw.act(local.position))
            < 0.0003
            && abs(
              simd_dot(
                node.orientation(relativeTo: stage.root).vector,
                (yaw * local.rotation).vector)) > 0.99999
            && simd_distance(node.scale, SIMD3<Float>(repeating: 1)) < 0.00001
            && simd_distance(model.mesh.bounds.extents, SIMD3(size)) < 0.00001
            && simd_length(model.mesh.bounds.center) < 0.00001,
          "transform/size \(name)")
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let rasterDefaults = SimpleMaterial()
        try check(
          material.color.tint.getRed(&r, green: &g, blue: &b, alpha: &a)
            && simd_distance(SIMD3(Float(r), Float(g), Float(b)), SIMD3(tint)) < 0.00001
            && a == 1 && material.color.texture == nil
            && material.roughness == .float(assembly.roughness)
            && material.metallic == .float(assembly.metallic)
            && material.triangleFillMode == .fill
            && material.faceCulling == rasterDefaults.faceCulling
            && material.readsDepth == rasterDefaults.readsDepth
            && material.writesDepth == rasterDefaults.writesDepth, "material \(name)")
      }
      for proxy in library.proxies {
        let local = MannequinJointPose(proxy.position + proxy.rotation)
        let name = "hero.proxy.\(proxy.name)"
        try part(
          name, local: world[proxy.bone].applying(local), size: proxy.size,
          colour: proxy.accent ? "accent" : "limb")
        let node = try entity(name)
        try check(
          simd_distance(node.position, local.position) < 0.00001
            && abs(simd_dot(node.orientation.vector, local.rotation.vector)) > 0.99999,
          "local proxy \(name)")
      }
      let identity = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
      let held = MannequinJointPose(position: hilt, rotation: turn)
      try part(
        "hero.blade",
        local: held.applying(
          .init(
            position: [0, 0, -e.bladeSize[2] / 2],
            rotation: identity)),
        size: e.bladeSize, colour: "blade")
      try part("hero.crossguard", local: held, size: e.crossguardSize, colour: "grip")
      try part(
        "hero.grip", local: held.applying(.init(position: [0, 0, 0.09], rotation: identity)),
        size: e.gripSize, colour: "grip")
      let socket = try #require(library.sockets["L"])
      let left = world[library.index("hand.L")].applying(
        .init(position: .zero, rotation: simd_quatf(vector: SIMD4(socket))))
      try part(
        "hero.shield",
        local: .init(
          position:
            frame.clip == "guard"
            ? fixedShield : left.position + left.rotation.act([0, 0, -e.gripOffset]),
          rotation: frame.clip == "guard" ? identity : left.rotation),
        size: e.shieldSize, colour: "shield")

      let capturedNames = Set(frame.boxes.map(\.name))
      let expectedBoxNames = Set(
        library.proxies.map(\.name) + ["blade", "crossguard", "grip", "shield"])
      try check(
        frame.boxes.count == 21 && capturedNames == expectedBoxNames,
        "captured depth model coverage")
      let proxyNames = Set(library.proxies.map(\.name))
      for box in frame.boxes {
        try check(
          box.position.count == 3 && box.rotation.count == 4 && box.size.count == 3
            && box.colour.count == 3, "captured depth model shape")
        let node = try entity(
          proxyNames.contains(box.name) ? "hero.proxy.\(box.name)" : "hero.\(box.name)")
        let capturedRotation = SIMD4<Float>(box.rotation)
        try check(
          simd_distance(node.position(relativeTo: stage.root) - ground, SIMD3(box.position))
            < 0.0003
            && abs(simd_length(capturedRotation) - 1) < 0.00001
            && abs(simd_dot(node.orientation(relativeTo: stage.root).vector, capturedRotation))
              > 0.99999,
          "captured depth transform \(box.name)")
        let model = try #require(node.components[ModelComponent.self])
        let material = try #require(model.materials.first as? SimpleMaterial)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        try check(
          simd_distance(model.mesh.bounds.extents, SIMD3(box.size)) < 0.00001
            && material.color.tint.getRed(&r, green: &g, blue: &b, alpha: &a)
            && simd_distance(SIMD3(Float(r), Float(g), Float(b)), SIMD3(box.colour)) < 0.00001
            && a == 1,
          "captured depth size/colour \(box.name)")
      }
    }
  }
#endif
