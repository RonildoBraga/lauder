import Testing
import simd

@testable import Lauder

struct SprintTests {
  @Test
  func sprintMovesFasterAndSpendsStaminaOnlyDuringResolvedTravel() {
    var walk = DuelSimulation(heroPosition: .zero, obstacles: [], enemyEnabled: false)
    var sprint = walk
    advance(&walk, command: .init(movement: [1, 0]), seconds: 1)
    advance(&sprint, command: .init(movement: [1, 0], sprintHeld: true), seconds: 1)
    #expect(abs(walk.hero.position.x - 2.8) < 0.001)
    #expect(abs(sprint.hero.position.x - 4.2) < 0.001)
    #expect(walk.hero.stamina == DuelSimulation.maxStamina)
    #expect(abs(sprint.hero.stamina - 80) < 0.01)
    #expect(sprint.isSprinting)

    let before = sprint.hero.stamina
    sprint.step(.init(sprintHeld: true), deltaTime: 0.1)
    #expect(!sprint.isSprinting)
    #expect(sprint.hero.stamina == before)
  }

  @Test
  func aSolidWallStopsSprintWithoutContinuouslySpendingStamina() {
    var simulation = DuelSimulation(
      heroPosition: .zero,
      obstacles: [.init(minimum: [0.5, -5], maximum: [1, 5])], enemyEnabled: false)
    advance(&simulation, command: .init(movement: [1, 0], sprintHeld: true), seconds: 1)
    let position = simulation.hero.position
    let stamina = simulation.hero.stamina
    advance(&simulation, command: .init(movement: [1, 0], sprintHeld: true), seconds: 1)
    #expect(simulation.hero.position == position)
    #expect(!simulation.isSprinting)
    #expect(simulation.hero.stamina >= stamina)
    #expect(position.x < 0.13)
  }

  @Test
  func exhaustionRequiresReleaseRatherThanStutteringBackIntoSprint() {
    var simulation = DuelSimulation(heroPosition: .zero, obstacles: [], enemyEnabled: false)
    advance(&simulation, command: .init(movement: [1, 0], sprintHeld: true), seconds: 6)
    #expect(!simulation.isSprinting)
    #expect(simulation.hero.stamina > 1)
    let position = simulation.hero.position
    simulation.step(.init(movement: [1, 0], sprintHeld: true), deltaTime: 0.1)
    #expect(abs(simulation.hero.position.x - position.x - 0.28) < 0.001)
    simulation.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    simulation.step(.init(movement: [1, 0], sprintHeld: true), deltaTime: 0.1)
    #expect(simulation.isSprinting)
  }

  @Test
  func combatRequestsAndInterruptionsNeverSpendSprintStamina() {
    for command in [
      DuelCommand(movement: [1, 0], attackPressed: true, sprintHeld: true),
      DuelCommand(movement: [1, 0], guardHeld: true, sprintHeld: true),
      DuelCommand(movement: [1, 0], sprintHeld: true, dodgePressed: true),
    ] {
      var simulation = DuelSimulation(heroPosition: .zero, obstacles: [], enemyEnabled: false)
      simulation.step(command, deltaTime: DuelSimulation.fixedStep)
      #expect(!simulation.isSprinting)
      if let action = simulation.hero.action {
        #expect(abs(simulation.hero.stamina - (100 - action.profile.stamina)) < 0.001)
      } else {
        #expect(simulation.hero.stamina == 100)
      }
    }
    var simulation = DuelSimulation(heroPosition: .zero, obstacles: [], enemyEnabled: false)
    simulation.step(.init(movement: [1, 0], sprintHeld: true), deltaTime: 0.1)
    simulation.interrupt()
    simulation.step(.init(movement: [1, 0], sprintHeld: true), deltaTime: 0.1)
    #expect(!simulation.isSprinting)
    simulation.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    simulation.step(.init(movement: [1, 0], sprintHeld: true), deltaTime: 0.1)
    #expect(simulation.isSprinting)
  }

  @Test
  func focusedSprintCanRetreatAndRestoresEnemyFacingAfterRelease() {
    var simulation = DuelSimulation(
      heroPosition: .zero, enemyPosition: [0, -6], obstacles: [], enemyHome: [0, -6],
      enemyLeash: 10)
    simulation.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    #expect(simulation.isFocused)
    simulation.step(.init(movement: [0, 1], sprintHeld: true), deltaTime: 0.1)
    #expect(simulation.isSprinting && simulation.isFocused)
    #expect(abs(simulation.hero.position.y - 0.42) < 0.001)
    #expect(abs(simulation.hero.yaw) > 0.1)
    advance(&simulation, command: .neutral, seconds: 0.2)
    #expect(!simulation.isSprinting && simulation.isFocused)
    #expect(abs(simulation.hero.yaw) < 0.001)
  }

  @Test(arguments: ["controller", "keyboard", "touch"])
  func sprintButtonsCannotClearTheNeutralGate(source: String) {
    var raw = InputRules.Raw()
    switch source {
    case "controller": raw.controllerSprint = true
    case "keyboard": raw.keyboardSprint = true
    default: raw.touchSprint = true
    }
    var state = InputRules.State()
    #expect(sample(raw, state: &state) == .neutral)
    #expect(state.needsNeutralInput)
    #expect(sample(raw, state: &state) == .neutral)
    _ = sample(.init(), state: &state)
    #expect(!state.needsNeutralInput)
    #expect(sample(raw, state: &state).sprintHeld)
  }

  @Test(arguments: [false, true])
  func controllerAndTouchToggleOnceAndCombatOrPauseCancelTheLatch(touch: Bool) {
    var raw = InputRules.Raw()
    if touch { raw.touchSprint = true } else { raw.controllerSprint = true }
    var state = InputRules.State(needsNeutralInput: false)
    #expect(sample(raw, state: &state).sprintHeld)
    #expect(sample(raw, state: &state).sprintHeld)
    #expect(sample(.init(), state: &state).sprintHeld)
    #expect(!sample(raw, state: &state).sprintHeld)
    _ = sample(.init(), state: &state)
    #expect(sample(raw, state: &state).sprintHeld)
    #expect(!sample(.init(keyboardAttack: true), state: &state).sprintHeld)
    _ = sample(.init(), state: &state)
    #expect(sample(raw, state: &state).sprintHeld)
    #expect(sample(.init(keyboardPause: true), state: &state).pausePressed)
    #expect(!state.sprintLatched)
    #expect(!sample(raw, mode: .paused, state: &state).sprintHeld)
    #expect(!sample(raw, state: &state).sprintHeld)
  }

  @Test
  func keyboardSprintRemainsHeldAndTouchQuickTapKeepsTheStickFinger() {
    var state = InputRules.State(needsNeutralInput: false)
    #expect(sample(.init(keyboardSprint: true), state: &state).sprintHeld)
    #expect(sample(.init(keyboardSprint: true), state: &state).sprintHeld)
    #expect(!sample(.init(), state: &state).sprintHeld)
    var capture = TouchInput()
    capture.setStick([0.5, 0], isTouching: true, generation: 0)
    capture.setButton(.sprint, isPressed: true, generation: 0)
    capture.setButton(.sprint, isPressed: false, generation: 0)
    let first = capture.sample()
    #expect(first.touchSprint && first.touchIsTouching && first.touchStick == [0.5, 0])
    #expect(sample(first, state: &state).sprintHeld)
    #expect(sample(capture.sample(), state: &state).sprintHeld)
  }

  private func sample(
    _ raw: InputRules.Raw, mode: GameSession.Mode = .exploring,
    state: inout InputRules.State
  ) -> InputRules.Input {
    let result = InputRules.resolve(raw, mode: mode, state: state)
    state = result.state
    return result.input
  }

  private func advance(_ simulation: inout DuelSimulation, command: DuelCommand, seconds: Float) {
    for _ in 0..<Int(seconds * 120) {
      simulation.step(command, deltaTime: DuelSimulation.fixedStep)
    }
  }
}
