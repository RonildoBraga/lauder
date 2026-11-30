import RealityKit
import Testing
import simd

@testable import Lauder

@MainActor
struct EnvironmentVisibilityTests {
  @Test func parallelBodyEnvelopeFindsOcclusionBetweenTheOldAnchors() {
    let view = CameraProjection(
      eye: [0, 1, 10], target: [0, 1, 0], fieldOfView: 24, aspect: 1,
      orthographicHeight: 10)
    let low = SIMD3<Float>(0.3, 0.6, 2)
    let high = SIMD3<Float>(0.4, 0.8, 2.2)
    #expect(
      !EnvironmentVisibility.obstructs(
        minimum: low, maximum: high, points: [[0, 0.95, 0], [0, 1.7, 0]], projection: view))
    #expect(
      EnvironmentVisibility.obstructs(
        minimum: low, maximum: high, bodyMinimum: [-0.25, 0, -0.25],
        bodyMaximum: [0.6, 2, 0.6], towardCamera: [0, 0, 1]))
  }

  @Test(arguments: [
    SIMD3<Float>(1, 0, 0), [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1],
    [1, 1, 1], [-1, -1, -1],
  ])
  func parallelBodyEnvelopeHandlesZeroAxesAndRejectsBehindOrSeparateBoxes(
    direction: SIMD3<Float>
  ) {
    let unit = simd_normalize(direction)
    let front = unit * 3
    let radius = SIMD3<Float>(repeating: 0.2)
    let side = abs(unit.y) < 0.9 ? SIMD3<Float>(0, 1, 0) : [1, 0, 0]
    let separate = front + simd_normalize(simd_cross(unit, side)) * 3
    for (centre, expected) in [(front, true), (-front, false), (separate, false)] {
      #expect(
        EnvironmentVisibility.obstructs(
          minimum: centre - radius, maximum: centre + radius,
          bodyMinimum: [-0.5, -0.5, -0.5], bodyMaximum: [0.5, 0.5, 0.5],
          towardCamera: direction) == expected)
    }
  }

  @Test func parallelBodyEnvelopeRejectsRearContactAndZeroWidthGrazing() {
    let wall = DungeonLayout.groundWalls[6]
    let hero = SIMD3<Float>(wall.bounds.maximum.x + DuelArena.radius + PartyMotion.skin, 0, -3)
    let back = DuelArena.radius / sqrt(Float(2))
    let low = SIMD3<Float>(wall.bounds.minimum.x, 0.28, wall.bounds.minimum.y)
    let high = SIMD3<Float>(wall.bounds.maximum.x, wall.height, wall.bounds.maximum.y)
    for reach: Float in [0.6, 0.9] {
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: low, maximum: high, bodyMinimum: hero + [-back, 0, -back],
          bodyMaximum: hero + [reach, 2, reach], towardCamera: WorldCamera.offset))
    }
    #expect(
      !EnvironmentVisibility.obstructs(
        minimum: [-1, 0, 0], maximum: [0, 1, 1], bodyMinimum: .zero,
        bodyMaximum: [1, 1, 1], towardCamera: [1, 0, 0]))
    #expect(
      !EnvironmentVisibility.obstructs(
        minimum: [2, 0, 0], maximum: [3, 1, 1], bodyMinimum: .zero,
        bodyMaximum: [1, 1, 1], towardCamera: [1, 1, 0]))
    for scale: Float in [0.01, 1, 100] {
      #expect(
        EnvironmentVisibility.obstructs(
          minimum: [2, 0, 0], maximum: [3, 1.05, 1], bodyMinimum: .zero,
          bodyMaximum: [1, 1, 1], towardCamera: SIMD3<Float>(1, 1, 0) * scale))
    }
    #expect(
      !EnvironmentVisibility.obstructs(
        minimum: [2, 0, 0], maximum: [3, 1.05, 1], bodyMinimum: .zero,
        bodyMaximum: [1, 1, 1], towardCamera: [1, 1, 0], epsilon: 0.1))
  }

  @Test func parallelBodyEnvelopeRejectsInvalidInputs() {
    for direction: SIMD3<Float> in [.zero, [.nan, 0, 1], [0, .infinity, 1]] {
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: [2, 2, 2], maximum: [3, 3, 3], bodyMinimum: .zero,
          bodyMaximum: [1, 1, 1], towardCamera: direction))
    }
    for (low, high): (SIMD3<Float>, SIMD3<Float>) in [
      ([3, 2, 2], [2, 3, 3]), ([.nan, 2, 2], [3, 3, 3]),
      ([2, 2, 2], [3, .infinity, 3]),
    ] {
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: low, maximum: high, bodyMinimum: .zero,
          bodyMaximum: [1, 1, 1], towardCamera: [1, 1, 1]))
    }
    #expect(
      !EnvironmentVisibility.obstructs(
        minimum: [2, 2, 2], maximum: [3, 3, 3], bodyMinimum: [1, 0, 0],
        bodyMaximum: .zero, towardCamera: [1, 1, 1]))
    for epsilon: Float in [-1, .nan, .infinity] {
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: [2, 2, 2], maximum: [3, 3, 3], bodyMinimum: .zero,
          bodyMaximum: [1, 1, 1], towardCamera: [1, 1, 1], epsilon: epsilon))
    }
  }

  @Test func parallelBodyEnvelopeAgreesWithDenseRandomRayBounds() {
    let view = CameraProjection(
      eye: [0, 0, 10], target: .zero, fieldOfView: 24, aspect: 1, orthographicHeight: 10)
    var samples: [SIMD3<Float>] = []
    for x in 0...8 {
      for y in 0...8 {
        for z in 0...8 {
          samples.append([Float(x) / 8 - 0.5, Float(y) / 4 - 1, Float(z) / 8 - 0.5])
        }
      }
    }
    var seed: UInt64 = 0x4C61_7564_6572
    func random(_ low: Float, _ high: Float) -> Float {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1
      return low + (high - low) * Float(seed >> 40) / 16_777_216
    }
    var definiteHits = 0
    var definiteMisses = 0
    for index in 0..<1000 {
      var direction = simd_normalize(
        SIMD3<Float>(random(0.2, 1), random(0.2, 1), random(0.2, 1)))
      if index.isMultiple(of: 7) { direction = [1, 0, 0] }
      if index.isMultiple(of: 11) { direction = [0, 1, 0] }
      if index.isMultiple(of: 13) { direction = [0, 0, -1] }
      let basis = abs(direction.y) < 0.9 ? SIMD3<Float>(0, 1, 0) : [1, 0, 0]
      let right = simd_normalize(simd_cross(direction, basis))
      let up = simd_cross(direction, right)
      let origin = SIMD3<Float>(random(-8, 8), random(-8, 8), random(-8, 8))
      let depth = random(3, 7) * (index.isMultiple(of: 2) ? 1 : -1)
      let centre = origin + direction * depth + right * random(-2, 2) + up * random(-2, 2)
      let radius = SIMD3<Float>(random(0.2, 0.6), random(0.2, 0.6), random(0.2, 0.6))
      let low = centre - radius
      let high = centre + radius
      let actual = EnvironmentVisibility.obstructs(
        minimum: low, maximum: high, bodyMinimum: origin + [-0.5, -1, -0.5],
        bodyMaximum: origin + [0.5, 1, 0.5], towardCamera: direction)
      func sampledHit(padding: Float) -> Bool {
        samples.contains { sample in
          view.entry(
            along: .init(origin: origin + sample, direction: direction),
            minimum: low - SIMD3(repeating: padding), maximum: high + SIMD3(repeating: padding)
          ) != nil
        }
      }
      // An eroded blocker gives a definite positive with more than the 0.01m depth margin.
      // Expanding by half the grid spacing bounds every unsampled body point. Grid misses
      // near a boundary therefore cannot be mistaken for an exact negative oracle.
      if sampledHit(padding: -0.02) {
        definiteHits += 1
        #expect(actual, "A dense ray witnesses a hidden body point in case \(index)")
      }
      if !sampledHit(padding: 0.125) {
        definiteMisses += 1
        #expect(!actual, "No body ray can reach the blocker in case \(index)")
      }
    }
    #expect(definiteHits > 20 && definiteMisses > 400)
  }

  @Test func fullSilhouetteDetectsThinForegroundBetweenRaysButRejectsBehindIt() throws {
    for height: Float? in [nil, 12] {
      let view = CameraProjection(
        eye: [0, 10, 10], target: [0, 1, 0], fieldOfView: 44, aspect: 1,
        orthographicHeight: height)
      let points = try [SIMD2<Float>(0.4, 0.4), [0.6, 0.4], [0.6, 0.6], [0.4, 0.6]].map {
        let ray = try #require(view.ray(atScreen: $0))
        return ray.origin + ray.direction * 10
      }
      let centre = try #require(view.ray(atScreen: [0.5, 0.5]))
      let silhouette = try #require(
        EnvironmentVisibility.Silhouette(points: points, projection: view))
      let front = centre.origin + centre.direction * 8
      let behind = centre.origin + centre.direction * 12
      let radius = SIMD3<Float>(repeating: 0.02)
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: front - radius, maximum: front + radius, points: points, projection: view))
      #expect(silhouette.obstructs(minimum: front - radius, maximum: front + radius))
      #expect(!silhouette.obstructs(minimum: behind - radius, maximum: behind + radius))
      #expect(EnvironmentVisibility.Silhouette(points: [], projection: view) == nil)
      #expect(EnvironmentVisibility.Silhouette(points: [points[0]], projection: view) == nil)
    }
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
      state.update(position: [-14, -4], level: level)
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
        if world.run.currentLevel == .cellar && !world.run.isOnStairs && world.run.healingUsed {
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
      #expect(upstairs.isEnabledInHierarchy && cellar.isEnabledInHierarchy)
      #expect(!context.isEnabledInHierarchy)
      #expect(world.run.currentLevel == .ground && world.run.heroElevation == 0)
    }
  #endif

  @Test func aThinContourBetweenPointRaysStillIntersectsTheFullSilhouette() throws {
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
        !EnvironmentVisibility.obstructs(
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
    state.update(position: DungeonLayout.heroSpawn, level: .ground)
    #expect(!state.hidesRoof)
    #expect(!state.hidesStorey(.ground) && !state.hidesStorey(.upper))
    #expect(state.hidesStorey(.cellar))
    state.update(position: [-2, -1], level: .ground)
    #expect(state.hidesRoof && state.hidesStorey(.upper))
    #expect(!state.hidesStorey(.ground))
    state.update(position: [-2, -1], level: .upper)
    #expect(state.hidesRoof && !state.hidesStorey(.upper))
    state.update(position: [-14, -4], level: .cellar)
    #expect(state.hidesRoof && state.hidesStorey(.upper) && state.hidesStorey(.ground))
    #expect(!state.hidesStorey(.cellar))
  }

  @Test func aDoorwayDoesNotRestoreRoofWithTinyBoundaryOscillations() {
    var state = EnvironmentVisibility()
    state.update(position: [1.9, 0.75], level: .ground)
    #expect(state.insideBuilding)
    for x: Float in [2.01, 1.99, 2.1, 1.98, 2.25] {
      state.update(position: [x, 0.75], level: .ground)
      #expect(state.insideBuilding)
    }
    state.update(position: [2.4, 0.75], level: .ground)
    #expect(!state.insideBuilding)
    state.update(position: [2.1, 0.75], level: .ground)
    #expect(!state.insideBuilding)
  }

  @Test func parallelProjectionDetectsOffAxisBlockersAndRejectsGeometryBehindTheActor() throws {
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
        EnvironmentVisibility.obstructs(
          minimum: blocker - SIMD3(repeating: 0.1), maximum: blocker + SIMD3(repeating: 0.1),
          points: [point], projection: view))
      let behind = point + unit * 3
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: behind - SIMD3(repeating: 0.1), maximum: behind + SIMD3(repeating: 0.1),
          points: [point], projection: view))
      let wrong = point + [5, 3, 5]
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: wrong - SIMD3(repeating: 0.1), maximum: wrong + SIMD3(repeating: 0.1),
          points: [point], projection: view))
    }
  }
}
