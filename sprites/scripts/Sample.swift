import Foundation
import simd

// Compiled with the actual checked pose/rule sources. This is an offline snapshot sampler,
// not a second gameplay clock. Figure's small assembly constants are recipe-bound; P2 must
// independently compare these landmarks with actual Stage entities before claiming parity.
private struct Recipe: Decodable {
  struct Clip: Decodable {
    let name: String
    let mode: String
    let samples: Int?
    let samplesPerPhase: Int?
  }
  struct Equipment: Decodable {
    let bladeSize: [Float]
    let crossguardSize: [Float]
    let gripSize: [Float]
    let shieldSize: [Float]
    let weaponHeight: Float
    let hiltDistance: Float
    let gripOffset: Float
    let shieldHoldPosition: [Float]
  }
  let directionsDegrees: [Float]
  let clips: [Clip]
  let palette: [String: [Float]]
  let equipment: Equipment
  let hasShield: Bool?
}
private struct Box: Encodable {
  let name: String
  let position: [Float]
  let rotation: [Float]
  let size: [Float]
  let colour: [Float]
}
private struct Frame: Encodable {
  let id: String
  let clip: String
  let direction: Int
  let sample: Int
  let yawDegrees: Float
  let cycle: Float?
  let phase: String?
  let phaseProgress: Float?
  let poseTime: Float
  let normalisedRootXZ: [Float]
  let groundLift: Float
  let rightGripGap: Float
  let boxes: [Box]
  let landmarks: [String: [Float]]
}
private func xyz(_ p: SIMD3<Float>) -> [Float] { [p.x, p.y, p.z] }
private func xyzw(_ q: simd_quatf) -> [Float] { [q.imag.x, q.imag.y, q.imag.z, q.real] }

@main private struct Sample {
  static func main() throws {
    guard CommandLine.arguments.count == 4 else {
      fatalError("sample recipe.json pose.json output.json")
    }
    let recipe = try JSONDecoder().decode(
      Recipe.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
    let library = try JSONDecoder().decode(
      MannequinLibrary.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
    var frames: [Frame] = []
    for spec in recipe.clips {
      guard let clip = library.clips[spec.name] else { fatalError("Missing checked clip") }
      var samples: [(Float, String?, Float?, Float?, DuelAction?)] = []
      if spec.mode == "action" {
        let kind: DuelAction.Kind
        switch spec.name {
        case "slash": kind = .slash
        case "sweep": kind = .sweep
        case "thrust": kind = .thrust
        case "dodge": kind = .dodge
        default: fatalError("Unsupported capture action: \(spec.name)")
        }
        let profile = DuelAction(kind: kind, direction: [0, -1]).profile
        for (phaseIndex, phase) in [DuelAction.Phase.windup, .active, .recovery].enumerated() {
          for index in 0..<spec.samplesPerPhase! where phaseIndex == 0 || index > 0 {
            let progress = Float(index) / Float(spec.samplesPerPhase! - 1)
            let start: Float =
              phaseIndex == 0
              ? 0 : phaseIndex == 1 ? profile.windup : profile.windup + profile.active
            let duration: Float =
              phaseIndex == 0 ? profile.windup : phaseIndex == 1 ? profile.active : profile.recovery
            var action = DuelAction(kind: kind, direction: [0, -1])
            action.elapsed = start + progress * duration
            samples.append(
              (
                library.actionTime(spec.name, phase: phase, progress: progress),
                String(describing: phase), progress, nil, action
              ))
          }
        }
      } else if spec.mode == "reaction" {
        for index in 0..<spec.samples! {
          let progress = Float(index) / Float(spec.samples! - 1)
          let time = clip.eventStart + (clip.duration - clip.eventStart) * progress
          samples.append((time, nil, nil, nil, nil))
        }
      } else {
        for index in 0..<spec.samples! {
          let cycle: Float? = spec.mode == "cycle" ? Float(index) / Float(spec.samples!) : nil
          samples.append(((cycle ?? 0) * clip.duration, nil, nil, cycle, nil))
        }
      }
      for (sampleIndex, item) in samples.enumerated() {
        let (time, phase, progress, cycle, action) = item
        var world = library.world(library.sample(spec.name, time: time))
        let travel = SIMD3<Float>(world[0].position.x, 0, world[0].position.z)
        for index in world.indices { world[index].position -= travel }
        let guarding = spec.name == "guard"
        if guarding { library.brace(&world) }
        let lift = library.ground(&world)
        let equipment = recipe.equipment
        let angle = action?.bladeAngle ?? 0
        let turn = simd_quatf(angle: angle, axis: [0, 1, 0])
        let hiltDistance =
          action?.kind == .thrust
          ? action!.bladeReach - equipment.bladeSize[2] : equipment.hiltDistance
        let hilt =
          SIMD3<Float>(0, equipment.weaponHeight, 0) + turn.act([0, 0, -hiltDistance])
        let rightGrip = hilt + turn.act([0, 0, equipment.gripOffset])
        let gap = library.fitArm(side: "R", target: rightGrip, world: &world)
        let fixedShield = SIMD3<Float>(
          equipment.shieldHoldPosition[0], equipment.shieldHoldPosition[1],
          equipment.shieldHoldPosition[2])
        if guarding {
          _ = library.fitArm(
            side: "L", target: fixedShield + [0, 0, equipment.gripOffset], world: &world)
        }
        func socket(_ side: String) -> MannequinJointPose {
          let q = library.sockets[side]!
          return world[library.index("hand.\(side)")].applying(
            MannequinJointPose(
              position: .zero, rotation: simd_quatf(vector: SIMD4(q[0], q[1], q[2], q[3]))))
        }
        let left = socket("L")
        let shield =
          guarding ? fixedShield : left.position + left.rotation.act([0, 0, -equipment.gripOffset])
        let shieldRotation =
          guarding ? simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) : left.rotation
        var markers: [String: SIMD3<Float>] = [
          "ground": .zero, "root": world[0].position,
          "footL": world[library.index("foot.L")].position,
          "footR": world[library.index("foot.R")].position,
          "handL": left.position, "handR": socket("R").position,
          "rightGrip": rightGrip, "hilt": hilt,
          "bladeTip": hilt + turn.act([0, 0, -equipment.bladeSize[2]]),
        ]
        if recipe.hasShield ?? true {
          markers["shieldGrip"] = shield + shieldRotation.act([0, 0, equipment.gripOffset])
        }
        for (direction, degrees) in recipe.directionsDegrees.enumerated() {
          let yaw = simd_quatf(angle: degrees * .pi / 180, axis: [0, 1, 0])
          var boxes: [Box] = []
          func box(_ name: String, _ pose: MannequinJointPose, _ size: [Float], _ colour: String) {
            boxes.append(
              Box(
                name: name, position: xyz(yaw.act(pose.position)),
                rotation: xyzw(yaw * pose.rotation), size: size, colour: recipe.palette[colour]!))
          }
          for proxy in library.proxies {
            let local = MannequinJointPose(proxy.position + proxy.rotation)
            box(
              proxy.name, world[proxy.bone].applying(local), proxy.size,
              proxy.accent ? "accent" : "limb")
          }
          let weapon = MannequinJointPose(position: hilt, rotation: turn)
          for (name, position, size, colour) in [
            (
              "blade", SIMD3<Float>(0, 0, -equipment.bladeSize[2] / 2), equipment.bladeSize, "blade"
            ),
            ("crossguard", .zero, equipment.crossguardSize, "grip"),
            ("grip", [0, 0, 0.09], equipment.gripSize, "grip"),
          ] {
            box(
              name,
              weapon.applying(
                MannequinJointPose(
                  position: position, rotation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1))), size,
              colour)
          }
          if recipe.hasShield ?? true {
            box(
              "shield", MannequinJointPose(position: shield, rotation: shieldRotation),
              equipment.shieldSize, "shield")
          }
          frames.append(
            Frame(
              id: "\(spec.name).d\(direction).s\(sampleIndex)", clip: spec.name,
              direction: direction, sample: sampleIndex, yawDegrees: degrees,
              cycle: cycle, phase: phase, phaseProgress: progress, poseTime: time,
              normalisedRootXZ: [travel.x, travel.z], groundLift: lift, rightGripGap: gap,
              boxes: boxes, landmarks: markers.mapValues { xyz(yaw.act($0)) }))
        }
      }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(frames).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
  }
}
