#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct P0ProjectionTests {
    @Test
    func presentationStylesKeepTheSameRouteCameraAndFootAnchorAcrossStoreysAndRetry() throws {
      let continuous = GameWorld(style: .continuous)
      let stepped = GameWorld(style: .stepped)
      let route = try #require(PlaytestRunner(scenario: "outdoor-shortcut"))
      let comparison = try #require(PlaytestRunner(scenario: "outdoor-shortcut"))
      var sawFocus = false
      var sawIntermediateStairHeight = false
      var frames = 0
      while !route.isFinished && frames < 60 * 185 {
        let input = route.input(world: continuous)
        #expect(input == comparison.input(world: stepped))
        continuous.update(raw: input, deltaTime: 1 / 60)
        stepped.update(raw: input, deltaTime: 1 / 60)
        #expect(continuous.run.hero == stepped.run.hero)
        #expect(continuous.run.enemy == stepped.run.enemy)
        #expect(continuous.run.outcome == stepped.run.outcome)
        #expect(continuous.run.currentLevel == stepped.run.currentLevel)
        #expect(continuous.run.heroElevation == stepped.run.heroElevation)
        #expect(continuous.run.isFocused == stepped.run.isFocused)
        #expect(continuous.retries == stepped.retries)
        try expectRegistration(continuous, stepped)
        sawFocus = sawFocus || continuous.run.isFocused
        let elevation = continuous.run.heroElevation
        sawIntermediateStairHeight =
          sawIntermediateStairHeight
          || (continuous.run.isOnStairs && abs(elevation) > 0.01 && abs(elevation) < 2.99)
        route.record(world: continuous, deltaTime: 1 / 60, milliseconds: 0)
        comparison.record(world: stepped, deltaTime: 1 / 60, milliseconds: 0)
        frames += 1
      }
      let control = try #require(route.summary)
      let candidate = try #require(comparison.summary)
      #expect(control.passed, "\(control.failures)")
      #expect(candidate.passed, "\(candidate.failures)")
      #expect(control.levelsVisited == [-1, 0, 1] && candidate.levelsVisited == [-1, 0, 1])
      #expect(control.retries == 1 && candidate.retries == 1)
      #expect(control.outcome == "won" && candidate.outcome == "won")
      #expect(sawFocus && sawIntermediateStairHeight)
    }

    @Test
    func pauseAndNativeRestartKeepTheSameRegistrationAndReleaseGateInBothStyles() throws {
      let continuous = GameWorld(style: .continuous)
      let stepped = GameWorld(style: .stepped)
      let worlds = [continuous, stepped]
      for world in worlds {
        world.update(raw: .init(), deltaTime: 1 / 60)
        for _ in 0..<20 { world.update(raw: .init(up: true), deltaTime: 1 / 60) }
        world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
      }
      let frozenTime = continuous.simulation.elapsed
      let frozenView = continuous.projection(aspect: 2.16)
      for world in worlds {
        #expect(world.isPaused)
        for _ in 0..<20 {
          world.update(
            raw: .init(controllerAttack: true, controllerDodge: true, right: true),
            deltaTime: 1 / 60)
        }
        #expect(world.simulation.elapsed == frozenTime)
        #expect(world.projection(aspect: 2.16).eye == frozenView.eye)
        world.update(raw: .init(), deltaTime: 1 / 60)
        world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
        #expect(!world.isPaused && world.controls.needsNeutralInput)
        world.update(raw: .init(controllerAttack: true), deltaTime: 1 / 60)
        #expect(world.simulation.elapsed == frozenTime)
        world.update(raw: .init(), deltaTime: 1 / 60)
        #expect(world.simulation.hero.action == nil)
      }
      try expectRegistration(continuous, stepped)
      for world in worlds {
        world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
        world.update(raw: .init(), deltaTime: 1 / 60)
        world.update(raw: .init(arrowDown: true), deltaTime: 1 / 60)
        world.update(raw: .init(), deltaTime: 1 / 60)
        world.update(raw: .init(keyboardAction: true), deltaTime: 1 / 60)
        #expect(!world.isPaused && world.retries == 1 && world.controls.needsNeutralInput)
        #expect(world.run.hero.position == DungeonLayout.heroSpawn)
        #expect(world.run.heroElevation == 0 && !world.run.shortcutOpen)
        #expect(world.simulation.elapsed == 0)
      }
      try expectRegistration(continuous, stepped)
    }

    @Test
    func captureBasisDistinguishesCameraYawFromActorFrontAndKeepsTheVerticalFootprint() throws {
      let offset = WorldCamera.offset(forPitch: 35)
      let span = WorldCamera.orthographicHeight(forPitch: 35)
      let towardViewer = simd_normalize(SIMD2(offset.x, offset.z))
      let frontYaw = Movement.yaw(towards: towardViewer)
      #expect(abs(frontYaw + 3 * .pi / 4) < 0.00001)
      #expect(simd_distance(Movement.facing(yaw: frontYaw), towardViewer) < 0.00001)
      for elevation: Float in [-3, 0, 3] {
        let rig = CameraRig(
          offset: offset, fieldOfView: WorldCamera.fieldOfView, over: [2, -4],
          orthographicHeight: span, elevation: elevation)
        let view = rig.projection(aspect: 2.16)
        let feet = try #require(view.screen(ofWorld: [2, elevation, -4]))
        let head = try #require(view.screen(ofWorld: [2, elevation + 1.85, -4]))
        #expect(abs(feet.y - head.y - 0.101041492) < 0.00001)
        let back = try #require(view.ground(atScreen: feet, elevation: elevation))
        #expect(simd_distance(back, [2, -4]) < 0.0001)
      }
    }

    /// Compare the authoritative root/ground pivot, not intentionally different joint silhouettes.
    private func expectRegistration(_ continuous: GameWorld, _ stepped: GameWorld) throws {
      let control = continuous.projection(aspect: 2.16)
      let candidate = stepped.projection(aspect: 2.16)
      #expect(control.eye == candidate.eye && control.target == candidate.target)
      #expect(control.fieldOfView == candidate.fieldOfView)
      #expect(control.orthographicHeight == candidate.orthographicHeight)
      let hero = continuous.run.hero
      let anchor = SIMD3<Float>(hero.position.x, continuous.run.heroElevation, hero.position.y)
      let actual = try #require(continuous.root.findEntity(named: "duel.hero"))
      let compared = try #require(stepped.root.findEntity(named: "duel.hero"))
      #expect(simd_distance(actual.position(relativeTo: continuous.root), anchor) < 0.00001)
      #expect(simd_distance(compared.position(relativeTo: stepped.root), anchor) < 0.00001)
      #expect(actual.scale == .one && compared.scale == .one)
      let expectedFacing = Movement.facing(yaw: hero.yaw)
      let facing = SIMD3<Float>(expectedFacing.x, 0, expectedFacing.y)
      #expect(simd_distance(actual.orientation.act([0, 0, -1]), facing) < 0.00001)
      #expect(simd_distance(compared.orientation.act([0, 0, -1]), facing) < 0.00001)
      let projected = try #require(control.screen(ofWorld: anchor))
      let registered = try #require(
        candidate.screen(ofWorld: compared.position(relativeTo: stepped.root)))
      #expect(simd_distance(projected, registered) < 0.00001)
    }
  }
#endif
