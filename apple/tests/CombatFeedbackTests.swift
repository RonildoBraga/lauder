import Testing

@testable import Lauder

@MainActor
struct CombatFeedbackTests {
  @Test func preparationAndContactsHaveDifferentImmediateCues() {
    var submitted: [CombatSound] = []
    let feedback = CombatFeedback(play: { submitted.append($0) }, stop: {})
    feedback.play([
      .prepared(.sweep), .prepared(.thrust), .swung(.hero), .swung(.enemy),
      .hit(.enemy), .blocked, .evaded, .finished(.won),
    ])
    #expect(submitted == [.prepareSweep, .prepareThrust, .swordSwing, .strikeBody, .strikeBlock])
    feedback.play([.guardBroken, .hit(.hero)])
    #expect(submitted.suffix(2) == [.strikeBlock, .strikeBody])
    #expect(CombatSound.cue(for: .prepared(.slash)) == nil)
    #expect(CombatSound.cue(for: .prepared(.dodge)) == nil)
  }

  @Test func interruptionDropsEventsAndResumptionReplaysNothing() {
    var submitted: [CombatSound] = []
    var stops = 0
    let feedback = CombatFeedback(play: { submitted.append($0) }, stop: { stops += 1 })
    feedback.play([.prepared(.sweep)])
    feedback.sessionInterrupted()
    #expect(stops == 1)
    feedback.play([.hit(.hero), .blocked])
    feedback.sessionMayResume(false)
    feedback.play([.prepared(.thrust)])
    #expect(submitted == [.prepareSweep])
    feedback.sessionMayResume(true)
    feedback.play([])
    #expect(submitted == [.prepareSweep], "no suspended queue or clip resumes")
    feedback.play([.hit(.enemy)])
    #expect(submitted == [.prepareSweep, .strikeBody])
    feedback.stop()
    #expect(stops == 2)
    feedback.play([])
    #expect(submitted.count == 2)
  }

  @Test(arguments: [DuelAction.Kind.sweep, .thrust])
  func enemyPreparationIsEmittedOnceAtAcceptanceAndNotAgainAfterInterruption(kind: DuelAction.Kind)
  {
    var duel = DuelSimulation(
      heroPosition: .zero, enemyPosition: [0, -1.7], obstacles: [], enemyEnabled: false)
    duel.beginEncounter(at: [0, -1.7], leash: 20, firstAttack: kind)
    var preparation: [DuelEvent] = []
    for _ in 0..<600 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      preparation += duel.takeEvents().filter {
        if case .prepared = $0 { true } else { false }
      }
      if duel.enemy.action != nil { break }
    }
    #expect(duel.enemy.action?.kind == kind && duel.enemy.action?.phase == .windup)
    #expect(preparation == [.prepared(kind)])
    #expect(duel.takeEvents().isEmpty)
    let accepted = duel.enemy.action
    duel.interrupt()
    #expect(duel.enemy.action == accepted)
    for _ in 0..<20 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      #expect(!duel.takeEvents().contains(.prepared(kind)))
    }
  }
}
