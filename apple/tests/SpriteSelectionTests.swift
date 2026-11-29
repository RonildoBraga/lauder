#if DEBUG
  import Testing
  import simd

  @testable import Lauder

  struct SpriteSelectionTests {
    @Test func phaseZeroAliasesSelectTheSharedBoundaryPicture() throws {
      let atlas = try SpriteAtlas.load()
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      var action = DuelAction(kind: .slash, direction: [0, -1])
      action.elapsed = action.profile.windup
      fighter.action = action
      let active = atlas.select(fighter: fighter, clip: "slash", time: 0)
      #expect(active.phase == "active" && active.phaseProgress == 0 && active.frame.sample == 4)
      action.elapsed += action.profile.active
      fighter.action = action
      let recovery = atlas.select(fighter: fighter, clip: "slash", time: 0)
      #expect(
        recovery.phase == "recovery" && recovery.phaseProgress == 0 && recovery.frame.sample == 8)
    }

    @Test func cycleSelectionWrapsWithoutAnIndependentTimer() throws {
      let atlas = try SpriteAtlas.load()
      let fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      let duration = atlas.clips["run"]!.duration
      #expect(atlas.select(fighter: fighter, clip: "run", time: 0).frame.sample == 0)
      #expect(atlas.select(fighter: fighter, clip: "run", time: duration).frame.sample == 0)
      #expect(atlas.select(fighter: fighter, clip: "run", time: duration * 0.5).frame.sample == 6)
      #expect(atlas.select(fighter: fighter, clip: "run", time: duration * 0.99).frame.sample == 0)
    }

    @Test func unsupportedCompositionsStayExplicitEvenWhenTheirBaseClipExists() throws {
      let atlas = try SpriteAtlas.load()
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      fighter.guarding = true
      #expect(atlas.select(fighter: fighter, clip: "run", time: 0.2).reasons == ["moving-guard"])
      fighter.guarding = false
      fighter.hitFlash = 0.1
      #expect(!atlas.select(fighter: fighter, clip: "slash", time: 0.2).supported)
      fighter.hitFlash = 0
      let backward = atlas.select(
        fighter: fighter, clip: "backward", time: 0.3, sourceDuration: 0.6)
      #expect(backward.frame.clip == "run" && backward.reasons == ["backward"])
      fighter.health = 0
      #expect(atlas.select(fighter: fighter, clip: "idle", time: 0).reasons == ["death"])
    }

    @Test(arguments: [DuelAction.Kind.dodge, .sweep, .thrust])
    func unsupportedActionsNeverDisplayAnAttackPicture(kind: DuelAction.Kind) throws {
      let atlas = try SpriteAtlas.load()
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      var action = DuelAction(kind: kind, direction: [0, -1])
      let p = action.profile
      for elapsed in [Float(0), p.windup, p.windup + p.active, action.duration] {
        action.elapsed = elapsed
        fighter.action = action
        let before = fighter
        let selected = atlas.select(
          fighter: fighter, clip: String(describing: kind), time: elapsed)
        #expect(selected.frame.clip == "idle" && selected.frame.sample == 0)
        #expect(selected.phase == nil && selected.phaseProgress == nil)
        #expect(selected.reasons.contains(String(describing: kind)))
        #expect(!selected.supported && fighter == before)
      }
    }

    @Test func sectorNoiseDemonstratesWhyAVisualRetentionMarginIsNeeded() throws {
      let atlas = try SpriteAtlas.load()
      let noise: [Float] = [-112.51, -112.49, -112.51, -112.49]
      #expect(Set(noise.map { atlas.direction(for: $0 * .pi / 180) }).count == 2)
      var heading = SpriteHeading()
      let initial = heading.select(yaw: -113 * .pi / 180, atlas: atlas)
      for degrees in noise {
        #expect(heading.select(yaw: degrees * .pi / 180, atlas: atlas) == initial)
      }
      #expect(heading.select(yaw: -110.49 * .pi / 180, atlas: atlas) != initial)
      heading = SpriteHeading()
      #expect(
        heading.select(yaw: -112.49 * .pi / 180, atlas: atlas)
          == atlas.direction(for: -112.49 * .pi / 180))
    }

    @Test func headingRetentionWrapsAcrossPiWithoutChangingTheDirection() throws {
      let atlas = try SpriteAtlas.load()
      var heading = SpriteHeading()
      #expect(heading.select(yaw: .pi - 0.0001, atlas: atlas) == 7)
      #expect(heading.select(yaw: -.pi + 0.0001, atlas: atlas) == 7)
    }
  }
#endif
