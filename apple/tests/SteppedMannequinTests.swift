import RealityKit
import Testing
import UIKit
import simd

@testable import Lauder

@MainActor
struct SteppedMannequinTests {
  @Test func heldBaseDoesNotFreezeThePropGripOrInventAnActionClock() throws {
    let mannequin = Mannequin(name: "held", color: .gray, style: .stepped)
    var fighter = fighter()
    var action = DuelAction(kind: .slash, direction: [0, -1])
    action.elapsed = 0.04
    fighter.action = action
    let first = SIMD3<Float>(0, 1.08, -0.27)
    mannequin.pose(fighter: fighter, deltaTime: 0, rightHand: first)
    let pelvis = try #require(mannequin.root.findEntity(named: "held.bone.pelvis"))
    let base = pelvis.transform
    let sampled = mannequin.sampledPoseTime
    let revision = mannequin.basePoseRevision

    action.elapsed += 0.02
    fighter.action = action
    let movedGrip = SIMD3<Float>(0.06, 1.08, -0.30)
    mannequin.pose(fighter: fighter, deltaTime: 1 / 120, rightHand: movedGrip)
    #expect(pelvis.transform == base)
    #expect(mannequin.sampledPoseTime == sampled && mannequin.basePoseRevision == revision)
    #expect(
      simd_distance(mannequin.rightHand.position(relativeTo: mannequin.root), movedGrip) < 0.001)
    #expect(fighter.action == action, "presentation cannot advance the authoritative clock")

    mannequin.pose(
      fighter: fighter, deltaTime: MannequinStyle.poseInterval + 0.0001, rightHand: movedGrip)
    #expect(mannequin.basePoseRevision == revision + 1)
    #expect(
      mannequin.sampledPoseTime
        == MannequinLibrary.shared.actionTime(
          "slash", phase: action.phase, progress: action.phaseProgress))
    #expect(pelvis.transform != base)
    action.elapsed = 0.03
    fighter.action = action
    mannequin.pose(fighter: fighter, deltaTime: 0, rightHand: movedGrip)
    #expect(mannequin.basePoseRevision == revision + 2, "same-phase authored-time rewind refreshes")
  }

  @Test(arguments: [MannequinStyle.stepped, .held])
  func phaseGuardReactionAndDeathRefreshImmediatelyEvenInsideOneBucket(style: MannequinStyle) throws
  {
    let mannequin = Mannequin(name: "events", color: .gray, style: style)
    var fighter = fighter()
    var action = DuelAction(kind: .slash, direction: [0, -1])
    fighter.action = action
    mannequin.pose(fighter: fighter, deltaTime: 0)
    var revision = mannequin.basePoseRevision
    for elapsed in [action.profile.windup, action.profile.windup + action.profile.active] {
      action.elapsed = elapsed
      fighter.action = action
      mannequin.pose(fighter: fighter, deltaTime: 0)
      #expect(mannequin.basePoseRevision == revision + 1)
      revision += 1
    }
    fighter.hitFlash = 0.08
    mannequin.pose(fighter: fighter, deltaTime: 0)
    #expect(mannequin.selectedClip == "slash" && mannequin.basePoseRevision == revision + 1)
    revision += 1
    fighter.hitFlash = 0.12
    mannequin.pose(fighter: fighter, deltaTime: 0)
    #expect(
      mannequin.basePoseRevision == revision + 1, "a renewed hit is not lost in the held pose")
    revision += 1
    fighter.hitFlash = 0
    mannequin.pose(fighter: fighter, deltaTime: 0)
    #expect(mannequin.selectedClip == "slash" && mannequin.basePoseRevision == revision + 1)
    revision += 1
    fighter.action = nil
    fighter.hitFlash = 0
    fighter.guarding = true
    mannequin.pose(fighter: fighter, deltaTime: 0)
    #expect(mannequin.selectedClip == "guard" && mannequin.basePoseRevision == revision + 1)
    revision += 1
    fighter.health = 0
    mannequin.pose(fighter: fighter, deltaTime: 0)
    #expect(mannequin.basePoseRevision == revision + 1)
    #expect(mannequin.root.position == SIMD3<Float>(0, 0.25, 0))
    #expect(abs(simd_length(mannequin.root.orientation.vector) - 1) < 0.00001)
    #expect(simd_distance(mannequin.root.orientation.act([0, 1, 0]), [0, 0, -1]) < 0.00001)
  }

  @Test(arguments: [MannequinStyle.stepped, .held])
  func travelAccumulatesEveryFrameWhilePoseIsHeldAndBlockedTravelStops(style: MannequinStyle) {
    let mannequin = Mannequin(name: "travel", color: .gray, style: style)
    var fighter = fighter()
    mannequin.pose(fighter: fighter, deltaTime: 0)
    let speed: Float = 2.8
    var distance: Float = 0
    var previousRevision = mannequin.basePoseRevision
    var refreshes = 0
    for _ in 0..<120 {
      let step = speed / 120
      fighter.position.y -= step
      distance += step
      mannequin.pose(fighter: fighter, deltaTime: 1 / 120)
      #expect(mannequin.selectedClip == "run")
      if mannequin.basePoseRevision != previousRevision {
        refreshes += 1
        #expect(
          abs(
            mannequin.sampledPoseTime - distance
              / MannequinLibrary.shared.clips["run"]!.nominalSpeed)
            < 0.00001,
          "distance from held frames must reach the next sampled pose")
      }
      previousRevision = mannequin.basePoseRevision
    }
    #expect((12...13).contains(refreshes))
    mannequin.pose(fighter: fighter, deltaTime: 1 / 120)
    #expect(mannequin.selectedClip == "idle", "wall-blocked movement does not animate footsteps")
  }

  @Test(arguments: [MannequinStyle.stepped, .held])
  func pauseHoldsTheActualJointsAndResetDiscardsTheSampleAndTravelHistory(style: MannequinStyle)
    throws
  {
    let mannequin = Mannequin(name: "reset", color: .gray, style: style)
    var fighter = fighter()
    mannequin.pose(fighter: fighter, deltaTime: 0)
    fighter.position.y -= 0.03
    mannequin.pose(fighter: fighter, deltaTime: 1 / 120)
    let leg = try #require(mannequin.root.findEntity(named: "reset.bone.thigh.L"))
    let frozen = leg.transform
    let revision = mannequin.basePoseRevision
    let sampled = mannequin.sampledPoseTime
    for _ in 0..<20 { mannequin.pose(fighter: fighter, deltaTime: 0) }
    #expect(leg.transform == frozen)
    #expect(mannequin.basePoseRevision == revision && mannequin.sampledPoseTime == sampled)
    mannequin.resetMotion()
    #expect(mannequin.basePoseRevision == 0 && mannequin.sampledPoseTime == 0)
    fighter.position = [8, 9]
    mannequin.pose(fighter: fighter, deltaTime: 0)
    #expect(mannequin.basePoseRevision == 1 && mannequin.selectedClip == "idle")
    #expect(
      mannequin.root.position == .zero
        && mannequin.root.orientation.vector == SIMD4<Float>(0, 0, 0, 1))
    #expect(mannequin.root.transform.matrix == matrix_identity_float4x4)
  }

  #if DEBUG
    @Test func stageSnapsOnlyTheMannequinAndMeasuresActualEntities() throws {
      for index in 0..<8 {
        for epsilon: Float in [-0.0001, 0.0001] {
          let yaw = Float(index) * .pi / 4 + .pi / 8 + epsilon
          let duel = DuelSimulation(heroYaw: yaw)
          for style in MannequinStyle.allCases {
            let stage = DuelStage(style: style)
            stage.present(duel, deltaTime: 0)
            let snapshot = stage.heroPresentation
            let body = try #require(stage.root.findEntity(named: "duel.hero"))
            let wrapper = try #require(stage.root.findEntity(named: "hero.drawn-facing"))
            let weapon = try #require(stage.root.findEntity(named: "hero.weapon"))
            #expect(wrapper.parent === body && weapon.parent === body)
            #expect(angleGap(snapshot.bodyYaw, yaw) < 0.00001)
            #expect(angleGap(snapshot.drawnYaw, style.drawnYaw(for: yaw)) < 0.00001)
            #expect(angleGap(snapshot.weaponYaw, yaw) < 0.00001)
            #expect(
              snapshot.basePoseRevision == 1 && snapshot.selectedClip == "idle" && snapshot.enabled)
            #expect(stage.enemyPresentation.enabled)
          }
        }
      }
    }

  #endif

  /// Natural reach is deliberately measured, never repaired by stretching or moving the weapon.
  @Test(
    arguments: [DuelAction.Kind.slash, .sweep, .thrust], [MannequinStyle.stepped, .held])
  func sectorEdgeGripsReportTheTrueReachGapDuringLiveActions(
    kind: DuelAction.Kind, style: MannequinStyle
  ) throws {
    let body = Entity()
    let wrapper = Entity()
    body.addChild(wrapper)
    let mannequin = Mannequin(name: "edges", color: .gray, style: style)
    wrapper.addChild(mannequin.root)
    var fighter = fighter()
    for sector in 0..<8 {
      for epsilon: Float in [-0.0001, 0.0001] {
        fighter.yaw = Float(sector) * .pi / 4 + .pi / 8 + epsilon
        body.orientation = simd_quatf(angle: fighter.yaw, axis: [0, 1, 0])
        wrapper.orientation = simd_quatf(
          angle: style.drawnYaw(for: fighter.yaw) - fighter.yaw, axis: [0, 1, 0])
        for step in 0...60 {
          var action = DuelAction(kind: kind, direction: [0, -1])
          action.elapsed = action.duration * Float(step) / 60
          fighter.action = action
          for flash: Float in [0, 0.1] {
            fighter.hitFlash = flash
            let target = grip(action)
            mannequin.pose(
              fighter: fighter, deltaTime: 1 / 120,
              rightHand: wrapper.convert(position: target, from: body))
            let actual = simd_distance(mannequin.rightHand.position(relativeTo: body), target)
            #expect(actual.isFinite && abs(actual - mannequin.rightGripGap) < 0.00001)
            #expect(fighter.action == action, "fitting cannot alter contact or its action clock")
          }
        }
      }
    }
  }

  @Test(arguments: [MannequinStyle.stepped, .held])
  func sectorEdgeGuardGripsReportTheTrueReachGap(style: MannequinStyle) {
    let mannequin = Mannequin(name: "guard-edge", color: .gray, style: style)
    var fighter = fighter()
    fighter.guarding = true
    for sector in 0..<8 {
      for epsilon: Float in [-0.0001, 0.0001] {
        fighter.yaw = Float(sector) * .pi / 4 + .pi / 8 + epsilon
        let inverse = simd_quatf(
          angle: fighter.yaw - style.drawnYaw(for: fighter.yaw), axis: [0, 1, 0])
        let target = inverse.act(SIMD3<Float>(-0.18, 1.05, -0.44))
        mannequin.pose(
          fighter: fighter, deltaTime: 1 / 120,
          rightHand: inverse.act([0, 1.08, -0.27]), leftHand: target)
        #expect(
          abs(
            simd_distance(mannequin.leftHand.position(relativeTo: mannequin.root), target)
              - mannequin.leftGripGap)
            < 0.00001)
      }
    }
  }

  private func fighter() -> DuelFighter {
    DuelFighter(position: .zero, yaw: 0, health: DuelSimulation.heroMaxHealth)
  }

  private func grip(_ action: DuelAction) -> SIMD3<Float> {
    let hilt: Float = action.kind == .thrust ? action.bladeReach - 1.70 : 0.35
    return SIMD3<Float>(0, 1.08, 0)
      + simd_quatf(angle: action.bladeAngle, axis: [0, 1, 0]).act([0, 0, -hilt + 0.08])
  }

  private func angleGap(_ a: Float, _ b: Float) -> Float { abs(atan2(sin(a - b), cos(a - b))) }
}
