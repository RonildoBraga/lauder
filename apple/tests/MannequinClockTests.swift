import RealityKit
import Testing
import UIKit
import simd

@testable import Lauder

@MainActor
struct MannequinClockTests {
  @Test(arguments: MannequinStyle.allCases)
  func spriteClockMatchesReferenceWithoutUpdatingHiddenJoints(style: MannequinStyle) throws {
    let reference = Mannequin(name: "reference", color: .gray, style: style)
    let clock = Mannequin(name: "clock", color: .gray, style: style)
    let pelvis = try #require(clock.root.findEntity(named: "clock.bone.pelvis"))
    let idle = pelvis.transform
    var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
    let kinds: [DuelAction.Kind] = [.slash, .sweep, .thrust, .dodge]
    var observed: Set<String> = []
    for frame in 0..<280 {
      fighter.action = nil
      fighter.guarding = false
      fighter.hitFlash = 0
      fighter.stagger = 0
      if frame < 20 {
        fighter.position.y -= 0.005
      } else if frame < 40 {
        fighter.position.y -= 0.05
      } else if frame < 60 {
        fighter.position.x += 0.04
      } else if frame < 220 {
        var action = DuelAction(kind: kinds[(frame - 60) / 40], direction: [0, -1])
        action.elapsed = action.duration * Float((frame - 60) % 40) / 40
        fighter.action = action
      } else if frame < 240 {
        fighter.guarding = true
      } else if frame < 260 {
        fighter.hitFlash = 0.1 * Float(260 - frame) / 20
      } else {
        fighter.stagger = 0.3 * Float(280 - frame) / 20
      }
      reference.pose(fighter: fighter, deltaTime: 1 / 60)
      clock.pose(fighter: fighter, deltaTime: 1 / 60, renderPose: false)
      #expect(clock.selectedClip == reference.selectedClip)
      #expect(clock.sampledPoseTime == reference.sampledPoseTime)
      #expect(clock.basePoseRevision == reference.basePoseRevision)
      #expect(pelvis.transform == idle, "the sprite clock must not write hidden joint transforms")
      observed.insert(clock.selectedClip)
    }
    #expect(
      Set(["walk", "run", "strafe_right", "slash", "sweep", "thrust", "dodge", "guard", "hit"])
        .isSubset(of: observed))
    clock.pose(fighter: fighter, deltaTime: 0)
    for bone in MannequinLibrary.shared.bones {
      let restored = try #require(clock.root.findEntity(named: "clock.bone." + bone.name))
      let expected = try #require(reference.root.findEntity(named: "reference.bone." + bone.name))
      #expect(
        restored.transform == expected.transform,
        "diagnostic restoration must populate every cached joint")
    }
  }
}
