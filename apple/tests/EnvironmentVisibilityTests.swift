import RealityKit
import Testing
import simd

@testable import Lauder

@MainActor
struct EnvironmentVisibilityTests {
  @Test func stableBodyEnvelopeDetectsPartialOcclusionBetweenSparseRays() {
    let view = CameraProjection(
      eye: [0, 1, 10], target: [0, 1, 0], fieldOfView: 24, aspect: 1,
      orthographicHeight: 10)
    let body = SectionCutaway.Body(at: .zero)
    let low = SIMD3<Float>(0.2, 0.6, 2)
    let high = SIMD3<Float>(0.25, 0.8, 2.2)
    #expect(
      !raysObstruct(
        minimum: low, maximum: high, points: [[0, 0.15, 0], [0, 0.95, 0], [0, 1.7, 0]],
        projection: view))
    #expect(SectionCutaway.obstructs(minimum: low, maximum: high, body: body, projection: view))
    #expect(
      !SectionCutaway.obstructs(
        minimum: low - [0, 0, 5], maximum: high - [0, 0, 5], body: body, projection: view))
  }

  @Test func transitionsFreezeOnPauseAndWaitBeforeRestoring() {
    var fade = EnvironmentPresentation.Appearance()
    fade.update(hidden: true, deltaTime: 0, immediate: true, delayRestore: true)
    #expect(fade.opacity == 0)
    for _ in 0..<30 {
      fade.update(hidden: false, deltaTime: 0, immediate: false, delayRestore: true)
    }
    #expect(fade.opacity == 0 && fade.clearTime == 0)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity == 0)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity > 0 && fade.opacity < 1)
    fade.update(hidden: true, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity == 0 && fade.clearTime == 0)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity == 1)
  }

  @Test func onlyStairsConnectedToTheVisibleFloorRemainVisible() {
    var state = EnvironmentVisibility()
    for level in DungeonLayout.Level.allCases {
      state.update(level: level, insideBuilding: true)
      for stair in DungeonLayout.stairs {
        #expect(state.hidesStair(stair) == (level != stair.from && level != stair.to))
      }
    }
  }

  #if DEBUG
    @Test func actualCellarCutawayHidesTheUpstairsRampAndRestoresItOnRestart() throws {
      let world = GameWorld()
      let runner = try #require(PlaytestRunner(scenario: "outdoor-journey"))
      let context = try #require(world.root.findEntity(named: "environment.cellar-context"))
      #expect(!context.isEnabledInHierarchy)
      var movingCellarFrames = 0
      var overlapFrames = 0
      var previousCellarPosition: SIMD2<Float>?
      for _ in 0..<(60 * 150) {
        let input = runner.input(world: world)
        world.update(raw: input, deltaTime: 1 / 60)
        runner.record(world: world, deltaTime: 1 / 60, milliseconds: 0)
        if world.run.visibilityLevel == .cellar {
          if let previous = previousCellarPosition,
            simd_distance(previous, world.run.hero.position) > 0.001
          {
            movingCellarFrames += 1
          }
          previousCellarPosition = world.run.hero.position
          let body = SIMD3<Float>(
            world.run.hero.position.x, world.run.heroElevation, world.run.hero.position.y)
          let projection = world.projection(aspect: 2)
          let overlapping = context.children.filter(\.isEnabledInHierarchy).contains { line in
            let bounds = line.visualBounds(relativeTo: world.root)
            return EnvironmentPresentation.contextOverlapsBody(
              minimum: bounds.min, maximum: bounds.max, body: body, projection: projection)
          }
          if overlapping { overlapFrames += 1 }
        }
        if world.run.currentLevel == .cellar && !world.run.isOnStairs && world.run.suppliesRecovered
        {
          break
        }
        if runner.isFinished { break }
      }
      try #require(world.run.currentLevel == .cellar && !world.run.isOnStairs)
      #expect(movingCellarFrames > 10, "the contour is checked during actual cellar movement")
      #expect(
        overlapFrames == 0, "no enabled contour may overlap the projected body, even mid-fade")
      for _ in 0..<60 { world.update(raw: .init(), deltaTime: 1 / 60) }
      let upstairs = try #require(world.root.findEntity(named: "environment.stair-group.0"))
      let cellar = try #require(world.root.findEntity(named: "environment.stair-group.1"))
      let upstairsRamp = try #require(upstairs.findEntity(named: "environment.stairs.0"))
      let upstairsTread = try #require(upstairs.findEntity(named: "environment.tread.0.6"))
      #expect(!upstairs.isEnabledInHierarchy)
      #expect(!upstairsRamp.isEnabledInHierarchy && !upstairsTread.isEnabledInHierarchy)
      #expect(cellar.isEnabledInHierarchy)
      let hero = try #require(world.root.findEntity(named: "duel.hero"))
      #expect(hero.isEnabledInHierarchy && abs(hero.position.y + 3) < 0.0001)
      #expect(context.isEnabledInHierarchy)
      #expect(context.components[OpacityComponent.self] == nil, "the settled contour is opaque")
      let visibleLines = context.children.filter(\.isEnabledInHierarchy)
      #expect(!visibleLines.isEmpty, "the cellar retains its position relative to the house")
      let projection = world.projection(aspect: 2)
      for line in context.children {
        #expect(line.components[CollisionComponent.self] == nil)
        let bounds = line.visualBounds(relativeTo: world.root)
        #expect(bounds.min.y >= 0 && bounds.max.y < 0.04)
        if line.isEnabledInHierarchy {
          #expect(line.components[OpacityComponent.self] == nil)
          #expect(
            !EnvironmentPresentation.contextOverlapsBody(
              minimum: bounds.min, maximum: bounds.max, body: hero.position, projection: projection)
          )
        }
      }
      world.restart()
      #expect(
        !upstairs.isEnabledInHierarchy && !cellar.isEnabledInHierarchy,
        "Restart seals the outside house")
      #expect(!context.isEnabledInHierarchy)
      #expect(world.run.currentLevel == .ground && world.run.heroElevation == 0)
    }
  #endif

  @Test func cellarContourProtectionCoversTheGapsBetweenSparsePointRays() throws {
    for span: Float? in [WorldCamera.orthographicHeight(forPitch: 35), nil] {
      let body = SIMD3<Float>(-12.5, -3, -4)
      let rig = CameraRig(
        offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: [body.x, body.z],
        orthographicHeight: span, elevation: body.y)
      let projection = rig.projection(aspect: 2)
      let betweenSamples = body + [0, 1.35, 0]
      let screen = try #require(projection.screen(ofWorld: betweenSamples))
      let ray = try #require(projection.ray(atScreen: screen))
      let atGround = ray.origin + ray.direction * ((0.015 - ray.origin.y) / ray.direction.y)
      let size = SIMD3<Float>(0.4, 0.025, 0.065)
      let minimum = atGround - size / 2
      let maximum = atGround + size / 2
      let sampled = [Float(0.15), 0.95, 1.7].map { body + SIMD3<Float>(0, $0, 0) }
      #expect(
        !raysObstruct(
          minimum: minimum, maximum: maximum, points: sampled, projection: projection))
      #expect(
        EnvironmentPresentation.contextOverlapsBody(
          minimum: minimum, maximum: maximum, body: body, projection: projection))
      #expect(
        !EnvironmentPresentation.contextOverlapsBody(
          minimum: minimum + [10, 0, 0], maximum: maximum + [10, 0, 0], body: body,
          projection: projection))
    }
  }

  @Test func floorsAreSelectedByBuildingContextNotGlobalHeight() {
    var state = EnvironmentVisibility()
    state.update(level: .ground, insideBuilding: false)
    #expect(!state.hidesRoof)
    #expect(!state.hidesStorey(.ground) && !state.hidesStorey(.upper))
    #expect(state.hidesStorey(.cellar))
    state.update(level: .ground, insideBuilding: true)
    #expect(state.hidesRoof && state.hidesStorey(.upper))
    #expect(!state.hidesStorey(.ground))
    state.update(level: .upper, insideBuilding: true)
    #expect(state.hidesRoof && !state.hidesStorey(.upper))
    state.update(level: .cellar, insideBuilding: true)
    #expect(state.hidesRoof && state.hidesStorey(.upper) && state.hidesStorey(.ground))
    #expect(!state.hidesStorey(.cellar))
  }

  @Test func doorwayEligibilityComesFromGameplayAndDoesNotFlickerDuringStickNudges() throws {
    var run = DungeonRun()
    let environment = EnvironmentPresentation()
    let camera = WorldCamera()
    for target: SIMD2<Float> in [[3, 3], [3, 0.75], [2.34, 0.75]] {
      for _ in 0..<900 {
        let offset = target - run.hero.position
        if simd_length(offset) < 0.02 { break }
        run.step(
          .init(movement: simd_normalize(offset) * min(1, simd_length(offset) * 8)),
          deltaTime: 1 / 60)
      }
      try #require(simd_distance(run.hero.position, target) < 0.04)
    }
    try #require(run.heroInsideBuilding)
    var low = run.hero.position.x
    var high = low
    for frame in 0..<360 {
      let direction: Float = frame % 24 < 12 ? 0.45 : -0.45
      run.step(.init(movement: [direction, 0]), deltaTime: 1 / 60)
      low = min(low, run.hero.position.x)
      high = max(high, run.hero.position.x)
      camera.reset(hero: run.hero.position, enemy: run.hero.position, isFocused: false)
      environment.present(run, projection: camera.projection(aspect: 2), deltaTime: 1 / 60)
      #expect(run.heroInsideBuilding && environment.interiorVisible)
      #expect(!environment.roofVisible)
    }
    #expect(low < 2.38 && high > 2.38, "Real movement crosses the body's entry threshold")
    // Fully clearing the doorway restores outside membership for both owners.
    for _ in 0..<30 { run.step(.init(movement: [1, 0]), deltaTime: 1 / 60) }
    camera.reset(hero: run.hero.position, enemy: run.hero.position, isFocused: false)
    environment.present(run, projection: camera.projection(aspect: 2), deltaTime: 1 / 60)
    #expect(!run.heroInsideBuilding && !environment.interiorVisible)
  }

  @Test func sharedProjectionDetectsOffAxisBlockersAndRejectsGeometryBehindTheActor() throws {
    for height: Float? in [WorldCamera.orthographicHeight(forPitch: 35), nil] {
      let rig = CameraRig(
        offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: .zero,
        orthographicHeight: height)
      let view = rig.projection(aspect: 2)
      let point = SIMD3<Float>(5, 1, -3)
      let screen = try #require(view.screen(ofWorld: point))
      let ray = try #require(view.ray(atScreen: screen))
      let unit = simd_normalize(ray.direction)
      let blocker = point - unit * 3
      #expect(
        SectionCutaway.obstructs(
          minimum: blocker - SIMD3(repeating: 0.1), maximum: blocker + SIMD3(repeating: 0.1),
          body: .init(minimum: point, maximum: point), projection: view))
      let behind = point + unit * 3
      #expect(
        !SectionCutaway.obstructs(
          minimum: behind - SIMD3(repeating: 0.1), maximum: behind + SIMD3(repeating: 0.1),
          body: .init(minimum: point, maximum: point), projection: view))
      let wrong = point + [5, 3, 5]
      #expect(
        !SectionCutaway.obstructs(
          minimum: wrong - SIMD3(repeating: 0.1), maximum: wrong + SIMD3(repeating: 0.1),
          body: .init(minimum: point, maximum: point), projection: view))
    }
  }

  private func raysObstruct(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, points: [SIMD3<Float>],
    projection: CameraProjection
  ) -> Bool {
    points.contains { point in
      guard let screen = projection.screen(ofWorld: point),
        let ray = projection.ray(atScreen: screen),
        let entry = projection.entry(along: ray, minimum: minimum, maximum: maximum)
      else { return false }
      let end = simd_dot(point - ray.origin, ray.direction) / simd_length_squared(ray.direction)
      return entry < end - 0.05
    }
  }
}
