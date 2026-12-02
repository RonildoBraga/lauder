#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct PlaytestTests {
    @Test(arguments: PlaytestRunner.scenarioNames)
    func scriptedDungeonRoutesUseTheRealInputAndSimulation(name: String) throws {
      let world = GameWorld()
      let runner = try #require(PlaytestRunner(scenario: name))
      var frames = 0
      var reducedSectionFrames = 0
      let cap = world.root.findEntity(named: "environment.section.house.cap")
      while !runner.isFinished && frames < 60 * 185 {
        let input = runner.input(world: world)
        world.update(raw: input, deltaTime: 1 / 60)
        runner.record(world: world, deltaTime: 1 / 60, milliseconds: 0)
        if cap?.isEnabledInHierarchy == true { reducedSectionFrames += 1 }
        let visible = Set(world.run.visibleEnemies.map(\.id))
        let space = DuelSpace.house(shortcutOpen: world.run.shortcutOpen)
        for opponent in world.run.enemies {
          if world.run.simulation.canEngage(opponent.fighter),
            space.canContact(from: opponent.fighter, to: world.run.hero)
              || world.run.isOnStairs && opponent.fighter.location.stair == nil
                && world.run.hero.location.connectedLevels.contains(opponent.fighter.location.level)
          {
            #expect(
              visible.contains(opponent.id),
              "a reachable landing threat and its owed action must stay visible")
            let entityName = opponent.id == 0 ? "duel.enemy" : "duel.enemy.\(opponent.id)"
            #expect(world.root.findEntity(named: entityName)?.isEnabledInHierarchy == true)
            if world.run.isOnStairs, opponent.fighter.location.stair == nil,
              DungeonLayout.level(opponent.fighter.location.level).elevation
                > world.run.heroElevation + 0.02
            {
              let floor = try #require(
                world.root.findEntity(
                  named: "environment.floor.\(opponent.fighter.location.level)"))
              #expect(floor.isEnabledInHierarchy, "the visible threat retains a supporting slab")
              #expect(
                (floor.components[OpacityComponent.self]?.opacity ?? 1) <= 0.22001,
                "an overhead support cannot conceal the controlled actor")
            }
          }
          if !world.run.simulation.canEngage(opponent.fighter) {
            #expect(!visible.contains(opponent.id), "A sealed room cannot grant x-ray visibility")
          }
        }
        if world.run.currentLevel == .upper, !world.run.isOnStairs {
          let floor = try #require(world.root.findEntity(named: "environment.floor.upper"))
          #expect(floor.isEnabledInHierarchy, "the occupied upstairs floor cannot cut itself away")
        }
        frames += 1
      }
      let summary = try #require(runner.summary)
      #expect(summary.passed, "\(name): \(summary.failures)")
      #expect(summary.renderer == "unprepared" && summary.gripMeasurement == "unprepared")
      #expect(
        summary.sceneSpriteFrames == 0, "headless rules cannot establish rendered sprite frames")
      #expect(summary.stepsCompleted == summary.steps)
      #expect(!summary.marks.isEmpty)
      #expect(summary.windupsWarned == summary.windupsObserved)
      if name != "outdoor-recovery" && name != "outdoor-sprint" && name != "outdoor-wall-contact"
        && name != "outdoor-cutaway"
      {
        #expect(summary.windupsObserved >= 2)
        #expect(summary.warningsShown == ["sweep", "thrust"])
      }
      switch name {
      case "outdoor-journey":
        #expect(summary.outcome == "won" && summary.heroHits >= 10 && summary.heroHealth > 0)
        #expect(summary.encountersCleared == [0, 1])
        #expect(summary.shortcutOpen && !summary.healingUsed && summary.suppliesRecovered)
        #expect(summary.retries == 0)
        #expect(summary.levelsVisited == [-1, 0])
        #expect(summary.minimumElevation < -2.99 && summary.maximumElevation == 0)
        #expect(summary.roofHiddenFrames > 0 && summary.cutawayFrames > 0)
      case "outdoor-recovery-detour":
        #expect(summary.outcome == "won" && summary.heroHealth == DuelSimulation.heroMaxHealth)
        #expect(summary.encountersCleared == [0])
        #expect(summary.shortcutOpen && summary.healingUsed && summary.suppliesRecovered)
        #expect(summary.retries == 0 && summary.levelsVisited == [-1, 0, 1])
        #expect(summary.minimumElevation < -2.99 && summary.maximumElevation > 2.99)
        #expect(
          summary.marks.contains { $0.name == "real injury leaves an upstairs recovery choice" })
        #expect(
          summary.marks.contains {
            $0.name == "upstairs medicine heals and optional control opens rear route"
          })
      case "outdoor-shortcut":
        #expect(summary.outcome == "won" && summary.heroHealth == 100)
        #expect(summary.encountersCleared.isEmpty && summary.heroHits == 0)
        #expect(summary.shortcutOpen && summary.suppliesRecovered && !summary.healingUsed)
        #expect(summary.retries == 1)
        #expect(summary.levelsVisited == [-1, 0, 1])
        #expect(summary.minimumElevation < -2.99 && summary.maximumElevation > 2.99)
        #expect(summary.roofHiddenFrames > 0 && summary.cutawayFrames > 0)
        #expect(summary.marks.contains { $0.name == "real combat death after earning shortcut" })
      case "outdoor-sprint":
        #expect(summary.heroHealth == 100 && summary.heroHits == 0)
        #expect(summary.stamina > 0 && summary.stamina < 60)
      case "outdoor-defence":
        #expect(summary.blocks > 0 && summary.evasions > 0)
        #expect(summary.heroHealth == DuelSimulation.heroMaxHealth)
        #expect(Set(summary.heroClips).isSuperset(of: ["walk", "guard", "dodge"]))
      case "outdoor-recovery":
        #expect(summary.retries == 1 && summary.heroHits == 0)
      case "outdoor-focus":
        #expect(summary.outcome == "fighting" && summary.heroHits >= 5 && summary.heroHealth > 0)
        #expect(summary.encountersCleared == [0])
        #expect(summary.blocks > 0 && summary.retries == 0 && !summary.focused)
      case "outdoor-lunge":
        #expect(summary.heroHits == 1 && summary.heroHealth == DuelSimulation.heroMaxHealth)
        #expect(summary.blocks >= 1 && summary.retries == 0)
        #expect(summary.marks.contains { $0.name == "sidestep avoids committed lunge" })
        #expect(summary.marks.contains { $0.name == "manual counter punishes recovery" })
      case "outdoor-retreat":
        #expect(summary.outcome == "fighting" && summary.heroHealth > 0 && summary.heroHits == 0)
        #expect(summary.encountersCleared.isEmpty && summary.retries == 0)
        #expect(!summary.healingUsed && summary.enemyHealth == DuelSimulation.enemyMaxHealth)
        #expect(
          summary.marks.contains { $0.name == "same guard pursues through door and around wall" })
        #expect(summary.maximumActiveEnemies == 1)
      case "outdoor-pursuit":
        #expect(summary.outcome == "fighting" && summary.heroHealth > 0 && summary.heroHits == 0)
        #expect(summary.encountersCleared.isEmpty && summary.retries == 0)
        #expect(summary.levelsVisited == [0, 1] && summary.maximumElevation > 2.99)
        #expect(
          summary.marks.contains { $0.name == "same guard walks upstairs and continues pursuit" })
      case "outdoor-pressure":
        #expect(summary.maximumActiveEnemies == 2 && summary.attackingEnemyIDs == [0, 1])
        #expect(summary.cellarPursuerIDs == [0, 1] && summary.retries == 1)
        #expect(summary.heroHealth == 100 && summary.outcome == "fighting")
        #expect(
          summary.marks.contains {
            $0.name == "careless stand against multiple enemies causes real defeat"
          })
      case "outdoor-wall-contact":
        #expect(summary.outcome == "fighting" && summary.heroHealth == 100 && summary.heroHits == 0)
        #expect(summary.maximumActiveEnemies == 0 && summary.encountersCleared.isEmpty)
        #expect(summary.roofHiddenFrames == 0 && summary.cutawayFrames == 0)
        #expect(summary.windupsObserved == 0 && summary.retries == 0)
        #expect(Set(summary.heroClips).isSuperset(of: ["idle", "walk", "run"]))
        #expect(
          summary.marks.contains { $0.name == "sustained inward stick remains stopped at wall" })
        #expect(
          summary.marks.contains { $0.name == "repeated inward stick remains stopped at wall" })
        #expect(
          summary.marks.contains {
            $0.name == "camera-forward stick presses and slides along wall"
          })
        #expect(
          summary.marks.contains {
            $0.name == "repeated camera-forward stick presses and slides along wall"
          })
      case "outdoor-cutaway":
        #expect(summary.steps == 6 && summary.stepsCompleted == 6)
        #expect(summary.outcome == "fighting" && summary.heroHealth == 100 && summary.heroHits == 0)
        #expect(summary.maximumActiveEnemies == 0 && summary.encountersCleared.isEmpty)
        #expect(summary.windupsObserved == 0 && summary.retries == 0)
        #expect(summary.levelsVisited == [0] && !world.interiorVisible)
        #expect(reducedSectionFrames > 0 && world.cutawayLevels.isEmpty)
        #expect(world.sectionValidationErrors.isEmpty)
        #expect(summary.marks.contains { $0.name == "north exterior reduces with interior sealed" })
        #expect(summary.marks.contains { $0.name == "west clearance restores the full exterior" })
      default: Issue.record("Unasserted scenario")
      }
    }

    @Test
    func unknownScenarioCannotSilentlyRunAnotherRoute() {
      #expect(PlaytestRunner(scenario: "unknown-duel") == nil)
      let world = GameWorld()
      world.startPlaytest("unknown-duel")
      #expect(world.playtest == nil)
      #expect(world.observation == "Unknown playtest: unknown-duel")
    }

    @Test(arguments: [20, 30, 59, 61])
    func pressureRouteEntersTheActualAlertRegionAtDifferentPresentationCadences(frameRate: Int)
      throws
    {
      let cadence = 1 / Float(frameRate)
      let world = GameWorld()
      let runner = try #require(PlaytestRunner(scenario: "outdoor-pressure"))
      var frames = 0
      while !runner.isFinished && frames < Int(185 / cadence) {
        world.update(raw: runner.input(world: world), deltaTime: cadence)
        runner.record(world: world, deltaTime: cadence, milliseconds: 0)
        frames += 1
      }
      let summary = try #require(runner.summary)
      #expect(summary.passed, "\(summary.failures)")
      #expect(summary.maximumActiveEnemies == 2 && summary.attackingEnemyIDs == [0, 1])
      #expect(summary.cellarPursuerIDs == [0, 1] && summary.retries == 1)
    }
  }
#endif
