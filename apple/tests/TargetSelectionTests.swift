import Testing
import simd

@testable import Lauder

struct TargetSelectionTests {
  @Test func explicitFocusDuringADodgeShowsTheSelectedOpponentWithoutRedirectingTravel() throws {
    var duel = DuelSimulation(
      heroPosition: .zero, obstacles: [], enemyEnabled: false,
      endsOnEnemyDefeat: false)
    duel.beginEncounter(at: [0, -2], leash: 20, firstAttack: .sweep, id: 0)
    duel.beginEncounter(at: [3, 0], leash: 20, firstAttack: .thrust, id: 1)
    duel.step(.init(movement: [1, 0], dodgePressed: true), deltaTime: DuelSimulation.fixedStep)
    #expect(duel.primaryOpponentID == 0)
    for _ in 0..<24 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    let before = try #require(duel.hero.action)
    let stamina = duel.hero.stamina
    let yaw = duel.hero.yaw
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    #expect(duel.isFocused && duel.primaryOpponentID == 1)
    #expect(duel.enemy == duel.opponents.first { $0.id == 1 }?.fighter)
    #expect(duel.hero.action?.kind == .dodge && duel.hero.action?.direction == before.direction)
    #expect(duel.hero.action!.elapsed > before.elapsed && duel.hero.stamina == stamina)
    #expect(duel.hero.yaw == yaw, "selecting a target cannot rotate committed dodge travel")
  }

  @Test(arguments: [false, true])
  func aDefeatedActionTargetDoesNotHideALivingOpponentOrLeaveAPhantomSelection(
    survivor: Bool
  ) throws {
    var duel = DuelSimulation(
      heroPosition: .zero, obstacles: [], enemyEnabled: false,
      endsOnEnemyDefeat: false)
    // Leashed flat control guards stay at their homes. Damage is still earned through
    // ordinary accepted slashes; no health, action or target-selection state is injected.
    duel.beginEncounter(at: [0, -1.2], leash: 0.1, firstAttack: .sweep, id: 0)
    if survivor { duel.beginEncounter(at: [6, 3], leash: 0.1, firstAttack: .thrust, id: 1) }
    for hit in 0..<7 {
      duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
      let direction = try #require(duel.hero.action).direction
      for _ in 0..<60 where duel.hitsLanded < hit + 1 {
        duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      }
      #expect(duel.hitsLanded == hit + 1)
      if hit < 6 {
        for _ in 0..<240 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
      } else {
        #expect(duel.defeatedOpponentIDs == [0] && duel.outcome == .fighting)
        #expect(duel.hero.action?.direction == direction, "selection never redirects an owed swing")
        #expect(duel.hero.action != nil && duel.hero.action?.contacted == true)
        if survivor {
          #expect(duel.primaryOpponentID == 1 && duel.enemyEnabled)
          #expect(duel.enemy == duel.opponents.first { $0.id == 1 }?.fighter)
          #expect(duel.enemy.health == DuelSimulation.enemyMaxHealth)
        } else {
          #expect(duel.primaryOpponentID == nil && !duel.enemyEnabled && duel.opponents.isEmpty)
          #expect(duel.enemy.health == 0, "the flat result keeps its last defeated fighter")
        }
      }
    }
  }
}
