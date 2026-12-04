import Testing
import simd

@testable import Lauder

struct InteriorMembershipTests {
  @Test func bothPortalPlanesAdmitTheBodyBeforeItTouchesTheShroud() {
    for doorway in DungeonLayout.doorways where doorway.spaces.contains("outdoors") {
      let direction: SIMD2<Float> = doorway.centre.x > 0 ? [1, 0] : [-1, 0]
      let distance = DuelArena.radius + PartyMotion.skin
      let touching = doorway.centre + direction * (distance - 0.02)
      #expect(!DungeonLayout.interiorContains(touching, level: .ground))
      #expect(InteriorMembership(position: touching, level: .ground).inside)
      #expect(InteriorMembership(position: doorway.centre, level: .ground).inside)
      #expect(
        !InteriorMembership(
          position: doorway.centre + direction * (distance + 0.02), level: .ground
        ).inside)
    }
  }

  @Test func entryAndExitHaveSeparateMarginsAtBothDoors() {
    for doorway in DungeonLayout.doorways where doorway.spaces.contains("outdoors") {
      let direction: SIMD2<Float> = doorway.centre.x > 0 ? [1, 0] : [-1, 0]
      let distance = DuelArena.radius + PartyMotion.skin
      var membership = InteriorMembership(
        position: doorway.centre + direction * (distance + 0.05), level: .ground)
      #expect(!membership.inside)
      membership.update(
        position: doorway.centre + direction * (distance - 0.02), level: .ground)
      #expect(membership.inside)
      for sample in 0..<30 {
        let jitter: Float = sample.isMultiple(of: 2) ? 0.06 : -0.06
        membership.update(
          position: doorway.centre + direction * (distance + jitter), level: .ground)
        #expect(membership.inside)
      }
      membership.update(
        position:
          doorway.centre + direction * (distance + InteriorMembership.exitClearance + 0.02),
        level: .ground)
      #expect(!membership.inside)
      membership.update(
        position: doorway.centre + direction * (distance + 0.1), level: .ground)
      #expect(!membership.inside, "An outside body must overlap again before re-entry")
    }
  }

  @Test func partialBodyOverlapAtEitherDoorJambDoesNotCreateALateralFlickerBoundary() {
    #expect(InteriorMembership(position: [2.3, 1.65], level: .ground).inside)
    for doorway in DungeonLayout.doorways where doorway.spaces.contains("outdoors") {
      let normal: SIMD2<Float> = doorway.centre.x > 0 ? [1, 0] : [-1, 0]
      let tangent = SIMD2<Float>(0, 1)
      let oldFullFitLimit = doorway.width / 2 - DuelArena.radius
      for side: Float in [-1, 1] {
        let start = doorway.centre + normal * 0.35 + tangent * side * (oldFullFitLimit - 0.03)
        var membership = InteriorMembership(position: start, level: .ground)
        #expect(membership.inside)
        var changes = 0
        var previous = membership.inside
        for sample in 0..<30 {
          let jitter: Float = sample.isMultiple(of: 2) ? 0.03 : -0.03
          let position =
            doorway.centre + normal * 0.35 + tangent * side * (oldFullFitLimit + jitter)
          #expect(InteriorMembership(position: position, level: .ground).inside)
          membership.update(position: position, level: .ground)
          if membership.inside != previous { changes += 1 }
          previous = membership.inside
        }
        #expect(changes == 0 && membership.inside)
        membership.update(
          position: doorway.centre + normal * 0.8 + tangent * side * (doorway.width / 2 + 0.5),
          level: .ground)
        #expect(!membership.inside, "The hold stays local to the opening's actual segment")
      }
    }
  }

  @Test func theDoorHoldDoesNotExtendAlongSolidFacadesOrToOtherFloors() {
    for (door, wall): (SIMD2<Float>, SIMD2<Float>) in [
      ([2.5, 0.75], [2.3 + DuelArena.radius + PartyMotion.skin, -3]),
      ([-18.65, -3], [-18.3 - DuelArena.radius - PartyMotion.skin, -5.5]),
    ] {
      var membership = InteriorMembership(position: [0, 0], level: .ground)
      membership.update(position: door, level: .ground)
      #expect(membership.inside, "The body-clearance hold is active at the real portal")
      membership.update(position: wall, level: .ground)
      #expect(!membership.inside, "Solid-wall contact cannot inherit doorway room eligibility")
    }
    var membership = InteriorMembership(position: [-2, -1], level: .upper)
    #expect(!membership.inside, "No upper-floor room exists in the current house")
    membership.update(position: [4, 4], level: .upper)
    #expect(!membership.inside, "An outdoor upper terrace is not an interior")
    membership.update(position: [-14, -4], level: .cellar)
    #expect(!membership.inside, "No cellar room exists in the current house")
    membership.update(position: [2.1, 0.75], level: .cellar)
    #expect(!membership.inside, "Ground door links cannot expose a cellar")
  }

  @Test func realDoorwayNudgesAndShortcutChangesPreserveOneMembershipState() {
    var duel = DuelSimulation(
      heroPosition: [2.38, 0.75], enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    #expect(duel.heroInsideBuilding)
    var changes = 0
    var previous = duel.heroInsideBuilding
    var minimum = duel.hero.position.x
    var maximum = minimum
    for segment in 0..<30 {
      if segment == 15 { duel.useHouse(shortcutOpen: true) }
      let direction: Float = segment.isMultiple(of: 2) ? 0.45 : -0.45
      for _ in 0..<24 {
        duel.step(.init(movement: [direction, 0]), deltaTime: DuelSimulation.fixedStep)
        if duel.heroInsideBuilding != previous { changes += 1 }
        previous = duel.heroInsideBuilding
        minimum = min(minimum, duel.hero.position.x)
        maximum = max(maximum, duel.hero.position.x)
      }
    }
    #expect(duel.elapsed > 5.99 && maximum - minimum > 0.24)
    #expect(changes == 0 && duel.heroInsideBuilding)
    for _ in 0..<60 {
      duel.step(.init(movement: [1, 0]), deltaTime: DuelSimulation.fixedStep)
    }
    #expect(!duel.heroInsideBuilding)
  }

  @Test func exitingThenPushingAlongTheSolidEastWallDoesNotKeepTheRoomOpen() throws {
    var duel = DuelSimulation(
      heroPosition: [1.8, 0.75], enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    for target: SIMD2<Float> in [[2.5, 0.75], [2.8, -3]] {
      for _ in 0..<600 {
        let offset = target - duel.hero.position
        if simd_length(offset) < 0.035 { break }
        duel.step(
          .init(movement: simd_normalize(offset)), deltaTime: DuelSimulation.fixedStep)
      }
      try #require(simd_distance(duel.hero.position, target) < 0.035)
      #expect(duel.heroInsideBuilding == (target.y == 0.75))
    }
    for _ in 0..<120 {
      duel.step(.init(movement: [-1, 0]), deltaTime: DuelSimulation.fixedStep)
      #expect(!duel.heroInsideBuilding)
    }
    #expect(abs(duel.hero.position.x - (2.3 + DuelArena.radius + PartyMotion.skin)) < 0.005)
  }
}
