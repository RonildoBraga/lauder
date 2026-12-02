#if DEBUG
  import Testing

  @testable import Lauder

  struct DuelFeedbackEventTests {
    @Test func acceptedDodgeEmitsOnceAndInterruptionCannotReplayIt() {
      var duel = DuelSimulation(enemyEnabled: false)
      duel.step(.init(dodgePressed: true), deltaTime: DuelSimulation.fixedStep)
      #expect(duel.takeEvents() == [.actionStarted(.hero, .dodge)])
      duel.interrupt()
      for _ in 0..<20 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
      #expect(duel.takeEvents().isEmpty)
    }

    @Test func guardRejectedAttackHasNoPreparationCue() {
      var duel = DuelSimulation(enemyEnabled: false)
      duel.step(.init(attackPressed: true, guardHeld: true), deltaTime: DuelSimulation.fixedStep)
      #expect(duel.hero.action == nil)
      #expect(duel.takeEvents().isEmpty)
    }

    @Test func sentryPreparationPrecedesSwingAndDoesNotRepeatEveryTick() {
      var duel = DuelSimulation(heroPosition: [0, 1.4], enemyPosition: [0, 0])
      var accepted = false
      for _ in 0..<240 {
        duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
        let events = duel.takeEvents()
        if events.contains(.actionStarted(.enemy, .sweep)) {
          #expect(!events.contains(.swung(.enemy)))
          #expect(duel.enemy.action?.phase == .windup)
          accepted = true
          break
        }
      }
      #expect(accepted)
      for _ in 0..<5 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
      #expect(duel.takeEvents().isEmpty)
    }
  }
#endif
