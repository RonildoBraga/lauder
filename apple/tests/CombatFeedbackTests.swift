import Testing

@testable import Lauder

@MainActor
struct CombatFeedbackTests {
  @Test func sessionConfigurationFailureDoesNotPreparePlayers() {
    enum ConfigurationFailure: Error { case denied }
    var calls: [String] = []
    let failed = CombatFeedback.prepareAudio(
      configure: {
        calls.append("configure")
        throw ConfigurationFailure.denied
      },
      prepare: { calls.append("prepare") })
    #expect(!failed && calls == ["configure"], "preparation can activate audio even before play")
    calls.removeAll()
    let ready = CombatFeedback.prepareAudio(
      configure: { calls.append("configure") }, prepare: { calls.append("prepare") })
    #expect(ready && calls == ["configure", "prepare"])
  }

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

  @Test func aDeniedResumeHintAllowsFreshIntentOnlyAfterSuccessfulActivation() async {
    var submitted: [CombatSound] = []
    var attempts = 0
    var permitActivation = false
    let feedback = CombatFeedback(
      play: { submitted.append($0) }, stop: {},
      activate: {
        attempts += 1
        return permitActivation
      })
    feedback.sessionInterrupted()
    #expect(
      feedback.resumeAfterUserInput() == nil, "a live interruption cannot be cleared by input")
    #expect(attempts == 0)
    feedback.sessionMayResume(false)
    feedback.play([.hit(.hero)])
    #expect(submitted.isEmpty && attempts == 0, "the recommendation itself resumes nothing")
    await feedback.resumeAfterUserInput()?.value
    feedback.play([.blocked])
    #expect(attempts == 1 && submitted.isEmpty, "failed activation retains the gate")
    permitActivation = true
    await feedback.resumeAfterUserInput()?.value
    #expect(attempts == 2 && submitted.isEmpty, "success still replays no earlier event")
    feedback.play([.hit(.enemy)])
    #expect(submitted == [.strikeBody])
  }

  @Test func pauseInvalidatesAnOutstandingActivationWithoutReplayingItsEvents() async throws {
    var submitted: [CombatSound] = []
    var completion: CheckedContinuation<Bool, Never>?
    let feedback = CombatFeedback(
      play: { submitted.append($0) }, stop: {},
      activate: { await withCheckedContinuation { completion = $0 } })
    feedback.sessionInterrupted()
    feedback.sessionMayResume(false)
    let task = try #require(feedback.resumeAfterUserInput())
    while completion == nil { await Task.yield() }
    #expect(feedback.resumeAfterUserInput() == nil, "only one activation is in flight")
    feedback.play([.prepared(.thrust)])
    feedback.stop()
    completion?.resume(returning: true)
    await task.value
    feedback.play([.hit(.enemy)])
    #expect(submitted.isEmpty, "a late activation result cannot reopen a cancelled generation")
    feedback.sessionBecameActive()
    #expect(submitted.isEmpty, "actual system activation does not replay clips either")
    feedback.play([.blocked])
    #expect(submitted == [.strikeBlock])
  }
}
